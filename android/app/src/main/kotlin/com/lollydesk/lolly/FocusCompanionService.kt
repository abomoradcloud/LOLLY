package com.lollydesk.lolly

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

internal class FocusCompanionService : Service() {
    internal data class Session(
        val id: String,
        val target: Long?,
        val remaining: Long,
        val overlay: Boolean,
        val notifications: Boolean,
        val breakPeriod: Boolean,
    )

    private val handler = Handler(Looper.getMainLooper())
    private val tick = Runnable { refreshTimer() }
    private val windows by lazy { requireNotNull(getSystemService(WindowManager::class.java)) }
    private val notifications by lazy { requireNotNull(getSystemService(NotificationManager::class.java)) }
    private val position by lazy { getSharedPreferences("companion_position", MODE_PRIVATE) }
    private var overlay: LinearLayout? = null
    private var timerLabel: TextView? = null
    private var deadline: Long? = null
    private var current: Session? = null
    private var foreground = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(
                NotificationChannel(TIMER_CHANNEL, "Focus timer", NotificationManager.IMPORTANCE_LOW),
            )
            notifications.createNotificationChannel(
                NotificationChannel(DONE_CHANNEL, "Session complete", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        starting = false
        val session = pending
        if (session == null) {
            stopSelf(startId)
        } else {
            display(session)
        }
        return START_NOT_STICKY
    }

    private fun display(session: Session) {
        val previous = current
        if (previous == null || previous.id != session.id || previous.target != session.target) {
            deadline = session.target?.let {
                SystemClock.elapsedRealtime() + (it - System.currentTimeMillis()).coerceAtLeast(0)
            }
        }
        current = session
        val builder = notification(TIMER_CHANNEL)
            .setContentTitle(if (session.breakPeriod) "Lolly break timer" else "Lolly focus timer")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
        if (session.target != null) {
            builder.setWhen(session.target).setUsesChronometer(true).setChronometerCountDown(true)
        } else {
            builder.setContentText("Paused · ${timeText(session.remaining)}")
        }
        val notification = builder.build()
        if (!foreground) {
            startForeground(TIMER_NOTIFICATION, notification)
            foreground = true
        } else {
            notifications.notify(TIMER_NOTIFICATION, notification)
        }
        syncOverlay()
        refreshTimer()
    }

    private fun refreshTimer() {
        handler.removeCallbacks(tick)
        val session = current ?: return
        val target = deadline
        val remaining = target?.let { it - SystemClock.elapsedRealtime() } ?: session.remaining
        if (remaining <= 0 && target != null) {
            finish(completed = true)
            return
        }
        timerLabel?.text = timeText(remaining)
        if (target != null) handler.postDelayed(tick, (remaining - 1) % 1000 + 1)
    }

    private fun finish(completed: Boolean) {
        val session = current
        current = null
        pending = null
        starting = false
        handler.removeCallbacks(tick)
        removeOverlay()
        if (completed && session != null) {
            lastCompleted = session.id
            if (session.notifications && notificationsAllowed(this)) {
                notifications.notify(
                    DONE_NOTIFICATION,
                    notification(DONE_CHANNEL)
                        .setContentTitle(if (session.breakPeriod) "Break complete" else "Focus complete")
                        .setAutoCancel(true)
                        .build(),
                )
            }
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        foreground = false
        if (instance === this) instance = null
        stopSelf()
    }

    @Suppress("DEPRECATION")
    private fun notification(channel: String): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channel)
        } else {
            Notification.Builder(this)
                .setPriority(if (channel == TIMER_CHANNEL) Notification.PRIORITY_LOW else Notification.PRIORITY_DEFAULT)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(
                PendingIntent.getActivity(
                    this, 0, focusIntent(), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
    }

    private fun focusIntent() = Intent(this, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        .putExtra(MainActivity.OPEN_FOCUS, true)

    private fun syncOverlay() {
        if (appVisible || current?.overlay != true || !Settings.canDrawOverlays(this)) {
            removeOverlay()
        } else if (overlay == null) {
            showOverlay()
            refreshTimer()
        }
    }

    @Suppress("DEPRECATION")
    private fun showOverlay() {
        val view = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(6), dp(4), dp(10), dp(4))
            background = GradientDrawable().apply {
                setColor(Color.rgb(62, 35, 74))
                cornerRadius = dp(10).toFloat()
            }
            contentDescription = "Open Lolly focus timer"
            setOnClickListener { startActivity(focusIntent()) }
        }
        val sprite = ImageView(this)
        val bitmap = try {
            assets.open("flutter_assets/assets/characters/lolly/focus_spritesheet.png").use {
                val sheet = BitmapFactory.decodeStream(it)
                if (sheet == null || sheet.width < sheet.height) null else {
                    android.graphics.Bitmap.createBitmap(sheet, 0, 0, sheet.height, sheet.height)
                }
            }
        } catch (_: java.io.IOException) {
            null
        }
        if (bitmap != null) {
            sprite.setImageDrawable(BitmapDrawable(resources, bitmap).apply {
                setFilterBitmap(false)
            })
            view.addView(sprite, LinearLayout.LayoutParams(dp(48), dp(48)))
        }
        val label = TextView(this).apply {
            setTextColor(Color.WHITE)
            textSize = 16f
            text = timeText(current?.remaining ?: 0)
        }
        view.addView(label)
        val params = WindowManager.LayoutParams(
            dp(if (bitmap != null) 130 else 77),
            dp(56),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = position.getInt("x", resources.displayMetrics.widthPixels - width - dp(12))
            y = position.getInt("y", dp(80))
        }
        clampPosition(params)
        enableDrag(view, params)
        try {
            windows.addView(view, params)
            overlay = view
            timerLabel = label
        } catch (_: WindowManager.BadTokenException) {
            return
        } catch (_: SecurityException) {
            return
        }
    }

    private fun enableDrag(view: LinearLayout, params: WindowManager.LayoutParams) {
        val slop = ViewConfiguration.get(this).scaledTouchSlop
        var originX = 0
        var originY = 0
        var downX = 0f
        var downY = 0f
        var dragging = false
        view.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    originX = params.x
                    originY = params.y
                    downX = event.rawX
                    downY = event.rawY
                    dragging = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - downX).roundToInt()
                    val dy = (event.rawY - downY).roundToInt()
                    dragging = dragging || abs(dx) > slop || abs(dy) > slop
                    if (dragging && view.isAttachedToWindow) {
                        params.x = originX + dx
                        params.y = originY + dy
                        clampPosition(params)
                        windows.updateViewLayout(view, params)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (dragging) {
                        position.edit().putInt("x", params.x).putInt("y", params.y).apply()
                    } else {
                        view.performClick()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> true
                else -> false
            }
        }
    }

    private fun clampPosition(params: WindowManager.LayoutParams) {
        val display = resources.displayMetrics
        params.x = params.x.coerceIn(0, (display.widthPixels - params.width).coerceAtLeast(0))
        params.y = params.y.coerceIn(0, (display.heightPixels - params.height).coerceAtLeast(0))
    }

    private fun removeOverlay() {
        overlay?.let { if (it.isAttachedToWindow) windows.removeView(it) }
        overlay = null
        timerLabel = null
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        removeOverlay()
        syncOverlay()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        removeOverlay()
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    private fun timeText(remaining: Long): String {
        val seconds = (remaining.coerceAtLeast(0) + 999) / 1000
        return String.format(Locale.getDefault(), "%02d:%02d", seconds / 60, seconds % 60)
    }

    companion object {
        private const val TIMER_CHANNEL = "focus_timer"
        private const val DONE_CHANNEL = "focus_done"
        private const val TIMER_NOTIFICATION = 10
        private const val DONE_NOTIFICATION = 11
        private var instance: FocusCompanionService? = null
        private var pending: Session? = null
        private var starting = false
        private var appVisible = false
        private var lastCompleted: String? = null

        fun notificationsAllowed(context: Context) =
            context.getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() == true

        fun setAppVisible(visible: Boolean) {
            appVisible = visible
            instance?.syncOverlay()
        }

        fun update(context: Context, session: Session?, completed: Boolean) {
            val serviceIntent = Intent(context, FocusCompanionService::class.java)
            if (session == null) {
                if (instance != null) {
                    instance?.finish(completed)
                } else {
                    pending = null
                    if (starting) context.stopService(serviceIntent)
                    starting = false
                }
                return
            }
            if (session.id == lastCompleted) return
            val enabled = (session.overlay && Settings.canDrawOverlays(context)) ||
                (session.notifications && notificationsAllowed(context))
            if (!enabled) {
                pending = null
                if (starting) context.stopService(serviceIntent)
                starting = false
                instance?.finish(completed = false)
                return
            }
            pending = session
            val currentService = instance
            if (currentService != null) {
                currentService.display(session)
            } else if (appVisible && !starting) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(serviceIntent)
                } else {
                    context.startService(serviceIntent)
                }
                starting = true
            }
        }
    }
}

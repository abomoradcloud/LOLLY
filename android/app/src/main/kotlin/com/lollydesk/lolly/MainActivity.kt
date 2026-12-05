package com.lollydesk.lolly

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var database: LollyDatabase? = null
    private var focusChannel: MethodChannel? = null
    private var permissionRequest: MethodChannel.Result? = null
    private var audio: MediaPlayer? = null
    private var openFocus = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        openFocus = intent?.getBooleanExtra(OPEN_FOCUS, false) == true
        intent?.removeExtra(OPEN_FOCUS)
        val storage = LollyDatabase(applicationContext)
        database = storage
        MethodChannel(messenger, "lolly/database").setMethodCallHandler(storage::handle)
        focusChannel = MethodChannel(messenger, "lolly/android_focus").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "update" -> {
                            val id = call.argument<String>("id")
                            val session = id?.let {
                                FocusCompanionService.Session(
                                    id = it,
                                    target = call.argument<Number>("target")?.toLong(),
                                    remaining = requireNotNull(
                                        call.argument<Number>("remaining"),
                                    ).toLong(),
                                    overlay = call.argument<Boolean>("overlay") == true,
                                    notifications = call.argument<Boolean>("notifications") == true,
                                    breakPeriod = call.argument<Boolean>("breakPeriod") == true,
                                )
                            }
                            FocusCompanionService.update(
                                this, session, call.argument<Boolean>("completed") == true,
                            )
                            result.success(null)
                        }
                        "takeOpenFocus" -> {
                            result.success(openFocus)
                            openFocus = false
                        }
                        "notificationAllowed" -> result.success(
                            FocusCompanionService.notificationsAllowed(this),
                        )
                        "overlayAllowed" -> result.success(Settings.canDrawOverlays(this))
                        "requestNotification" -> requestNotification(result)
                        "requestOverlay" -> {
                            if (!Settings.canDrawOverlays(this)) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("focus", error.message, null)
                }
            }
        }
        MethodChannel(messenger, "lolly/platform").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "play" -> {
                        playAudio(call.arguments as ByteArray)
                        result.success(null)
                    }
                    "stop" -> {
                        stopAudio()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("audio", error.message, null)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "lolly/database").setMethodCallHandler(null)
        MethodChannel(messenger, "lolly/platform").setMethodCallHandler(null)
        focusChannel?.setMethodCallHandler(null)
        focusChannel = null
        database?.dispose()
        database = null
        permissionRequest?.success(false)
        permissionRequest = null
        stopAudio()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        super.onStart()
        FocusCompanionService.setAppVisible(true)
    }

    override fun onStop() {
        FocusCompanionService.setAppVisible(false)
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (!intent.getBooleanExtra(OPEN_FOCUS, false)) return
        intent.removeExtra(OPEN_FOCUS)
        openFocus = true
        focusChannel?.invokeMethod("openFocus", null, object : MethodChannel.Result {
            override fun success(result: Any?) { openFocus = false }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    private fun requestNotification(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        ) {
            result.success(FocusCompanionService.notificationsAllowed(this))
        } else if (permissionRequest == null) {
            permissionRequest = result
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATIONS)
        } else {
            result.success(false)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATIONS) {
            permissionRequest?.success(FocusCompanionService.notificationsAllowed(this))
            permissionRequest = null
        }
    }

    private fun stopAudio() {
        audio?.release()
        audio = null
    }

    private fun playAudio(bytes: ByteArray) {
        stopAudio()
        val file = File.createTempFile("lolly-audio", ".wav", cacheDir)
        val player = MediaPlayer()
        try {
            file.writeBytes(bytes)
            player.setDataSource(file.path)
            player.setOnCompletionListener { if (audio == it) stopAudio() }
            player.setOnPreparedListener { if (audio == it) it.start() }
            player.setOnErrorListener { failed, _, _ ->
                if (audio == failed) stopAudio()
                true
            }
            audio = player
            player.prepareAsync()
        } catch (error: Exception) {
            player.release()
            audio = null
            throw error
        } finally {
            file.delete()
        }
    }

    companion object {
        const val OPEN_FOCUS = "com.lollydesk.lolly.OPEN_FOCUS"
        private const val NOTIFICATIONS = 100
    }
}

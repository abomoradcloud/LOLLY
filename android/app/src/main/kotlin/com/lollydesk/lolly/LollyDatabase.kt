package com.lollydesk.lolly

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteQuery
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

internal class LollyDatabase(context: Context) {
    private val path = context.getDatabasePath("lolly.sqlite")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var connection: SQLiteDatabase? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "run" && call.method != "close") {
            result.notImplemented()
            return
        }
        worker.execute {
            try {
                val value = if (call.method == "close") {
                    close()
                    null
                } else {
                    run(
                        requireNotNull(call.argument<List<Map<String, Any?>>>("commands")),
                        call.argument<Boolean>("transaction") == true,
                    )
                }
                main.post { result.success(value) }
            } catch (error: Exception) {
                main.post { result.error("database", error.message, null) }
            }
        }
    }

    fun dispose() {
        worker.execute { close() }
        worker.shutdown()
    }

    private fun open(): SQLiteDatabase {
        connection?.let { return it }
        path.parentFile?.mkdirs()
        return SQLiteDatabase.openOrCreateDatabase(path, null).also {
            it.setForeignKeyConstraintsEnabled(true)
            connection = it
        }
    }

    private fun close() {
        connection?.close()
        connection = null
    }

    private fun run(
        commands: List<Map<String, Any?>>,
        transaction: Boolean,
    ): List<List<Map<String, Any?>>> {
        val db = open()
        if (transaction) db.beginTransaction()
        try {
            val rows = commands.map { command ->
                val sql = command["statement"] as String
                val arguments = command["arguments"] as List<*>
                when {
                    sql.equals("PRAGMA foreign_keys = ON", ignoreCase = true) -> emptyList()
                    sql.startsWith("SELECT ", ignoreCase = true) ||
                        sql.equals("PRAGMA user_version", ignoreCase = true) ||
                        sql.startsWith("PRAGMA busy_timeout", ignoreCase = true) ->
                        read(db, sql, arguments)
                    else -> {
                        db.execSQL(sql, arguments.toTypedArray())
                        emptyList()
                    }
                }
            }
            if (transaction) db.setTransactionSuccessful()
            return rows
        } finally {
            if (transaction) db.endTransaction()
        }
    }

    private fun read(
        db: SQLiteDatabase,
        sql: String,
        arguments: List<*>,
    ): List<Map<String, Any?>> =
        db.rawQueryWithFactory({ _, driver, table, query ->
            arguments.forEachIndexed { index, value -> bind(query, index + 1, value) }
            android.database.sqlite.SQLiteCursor(driver, table, query)
        }, sql, null, null).use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    add(cursor.columnNames.indices.associate { index ->
                        cursor.getColumnName(index) to when (cursor.getType(index)) {
                            Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
                            Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(index)
                            Cursor.FIELD_TYPE_STRING -> cursor.getString(index)
                            Cursor.FIELD_TYPE_BLOB -> cursor.getBlob(index)
                            else -> null
                        }
                    })
                }
            }
        }

    private fun bind(query: SQLiteQuery, index: Int, value: Any?) {
        when (value) {
            null -> query.bindNull(index)
            is Int -> query.bindLong(index, value.toLong())
            is Long -> query.bindLong(index, value)
            is Double -> query.bindDouble(index, value)
            is ByteArray -> query.bindBlob(index, value)
            is String -> query.bindString(index, value)
            else -> error("Unsupported SQL parameter type")
        }
    }
}

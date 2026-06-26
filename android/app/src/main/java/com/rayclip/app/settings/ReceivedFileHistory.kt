package com.rayclip.app.settings

import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject

object ReceivedFileHistory {
    const val ACTION_CHANGED = "com.rayclip.app.RECEIVED_FILE_HISTORY_CHANGED"

    private const val PREFS_NAME = "rayclip_received_file_history"
    private const val KEY_ITEMS = "items"
    private const val MAX_ITEMS = 100

    data class Entry(
        val name: String,
        val uri: String,
        val mimeType: String,
        val sizeBytes: Long,
        val receivedAtMillis: Long,
    )

    fun list(context: Context): List<Entry> {
        val raw = prefs(context).getString(KEY_ITEMS, "[]").orEmpty()
        val array = runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
        return buildList {
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val name = obj.optString("name").takeIf { it.isNotBlank() } ?: continue
                val uri = obj.optString("uri").takeIf { it.isNotBlank() } ?: continue
                add(
                    Entry(
                        name = name,
                        uri = uri,
                        mimeType = obj.optString("mimeType", "application/octet-stream"),
                        sizeBytes = obj.optLong("sizeBytes", -1L),
                        receivedAtMillis = obj.optLong("receivedAtMillis", System.currentTimeMillis()),
                    )
                )
            }
        }
    }

    fun addAll(context: Context, entries: List<Entry>) {
        if (entries.isEmpty()) return
        val merged = (entries + list(context)).take(MAX_ITEMS)
        val array = JSONArray()
        merged.forEach { entry ->
            array.put(JSONObject().apply {
                put("name", entry.name)
                put("uri", entry.uri)
                put("mimeType", entry.mimeType)
                put("sizeBytes", entry.sizeBytes)
                put("receivedAtMillis", entry.receivedAtMillis)
            })
        }
        prefs(context).edit().putString(KEY_ITEMS, array.toString()).apply()
        context.sendBroadcast(Intent(ACTION_CHANGED).setPackage(context.packageName))
    }

    fun clear(context: Context) {
        prefs(context).edit().remove(KEY_ITEMS).apply()
        context.sendBroadcast(Intent(ACTION_CHANGED).setPackage(context.packageName))
    }

    fun uriOf(entry: Entry): Uri = Uri.parse(entry.uri)

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
}

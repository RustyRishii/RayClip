package com.rayclip.app.settings

import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.Executors

object ClipboardHistory {
    const val ACTION_CHANGED = "com.rayclip.app.CLIPBOARD_HISTORY_CHANGED"
    const val SOURCE_ANDROID = "android"
    const val SOURCE_MAC = "mac"

    private const val PREFS_NAME = "rayclip_clipboard_history"
    private const val KEY_ITEMS = "items"
    private const val MAX_AGE_MS = 10L * 24L * 60L * 60L * 1000L
    private const val MAX_ITEMS = 300
    private val io = Executors.newSingleThreadExecutor()

    data class Entry(
        val id: String,
        val text: String,
        val source: String,
        val createdAtMillis: Long,
    )

    fun list(context: Context): List<Entry> {
        val entries = read(context)
        val pruned = prune(entries)
        if (pruned.size != entries.size) write(context, pruned, notify = false)
        return pruned
    }

    fun add(context: Context, text: String, source: String) {
        val clean = text.trim()
        if (clean.isEmpty()) return
        val app = context.applicationContext
        io.execute { addNow(app, clean, source) }
    }

    private fun addNow(context: Context, clean: String, source: String) {
        val existing = list(context)
        if (existing.any { it.text == clean }) return
        val now = System.currentTimeMillis()
        val entry = Entry(
            id = UUID.randomUUID().toString(),
            text = clean,
            source = source,
            createdAtMillis = now,
        )
        val merged = (existing + entry)
            .sortedByDescending { it.createdAtMillis }
            .take(MAX_ITEMS)
        write(context, merged, notify = true)
    }

    fun delete(context: Context, id: String) {
        val updated = list(context).filterNot { it.id == id }
        write(context, updated, notify = true)
    }

    fun clear(context: Context) {
        val app = context.applicationContext
        io.execute { write(app, emptyList(), notify = true) }
    }

    private fun prune(entries: List<Entry>): List<Entry> {
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        return entries
            .filter { it.createdAtMillis >= cutoff && it.text.isNotBlank() }
            .sortedByDescending { it.createdAtMillis }
            .take(MAX_ITEMS)
    }

    private fun read(context: Context): List<Entry> {
        val raw = prefs(context).getString(KEY_ITEMS, "[]").orEmpty()
        val array = runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
        return buildList {
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val text = obj.optString("text").takeIf { it.isNotBlank() } ?: continue
                add(
                    Entry(
                        id = obj.optString("id").takeIf { it.isNotBlank() }
                            ?: UUID.randomUUID().toString(),
                        text = text,
                        source = obj.optString("source", SOURCE_ANDROID),
                        createdAtMillis = obj.optLong("createdAtMillis", System.currentTimeMillis()),
                    )
                )
            }
        }
    }

    private fun write(context: Context, entries: List<Entry>, notify: Boolean) {
        val array = JSONArray()
        entries.forEach { entry ->
            array.put(JSONObject().apply {
                put("id", entry.id)
                put("text", entry.text)
                put("source", entry.source)
                put("createdAtMillis", entry.createdAtMillis)
            })
        }
        prefs(context).edit().putString(KEY_ITEMS, array.toString()).apply()
        if (notify) {
            context.sendBroadcast(Intent(ACTION_CHANGED).setPackage(context.packageName))
        }
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
}

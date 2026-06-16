package io.rayclip.android

import android.content.Context

object BatterySnapshotStore {
    private const val PREFS_NAME = "rayclip_battery_snapshot"

    private const val KEY_LOCAL_NAME = "local_name"
    private const val KEY_LOCAL_PERCENT = "local_percent"
    private const val KEY_LOCAL_CHARGING = "local_charging"
    private const val KEY_LOCAL_UPDATED_AT = "local_updated_at"

    private const val KEY_PEER_NAME = "peer_name"
    private const val KEY_PEER_PERCENT = "peer_percent"
    private const val KEY_PEER_CHARGING = "peer_charging"
    private const val KEY_PEER_UPDATED_AT = "peer_updated_at"

    data class Reading(
        val name: String,
        val percent: Int?,
        val charging: Boolean,
        val updatedAtMs: Long,
    )

    data class Snapshot(
        val local: Reading,
        val peer: Reading,
    )

    fun load(context: Context): Snapshot {
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return Snapshot(
            local = Reading(
                name = prefs.getString(KEY_LOCAL_NAME, "").orEmpty()
                    .ifBlank { context.getString(R.string.battery_widget_phone_label) },
                percent = prefs.percentOrNull(KEY_LOCAL_PERCENT),
                charging = prefs.getBoolean(KEY_LOCAL_CHARGING, false),
                updatedAtMs = prefs.getLong(KEY_LOCAL_UPDATED_AT, 0L),
            ),
            peer = Reading(
                name = prefs.getString(KEY_PEER_NAME, "").orEmpty()
                    .ifBlank { context.getString(R.string.battery_widget_mac_fallback) },
                percent = prefs.percentOrNull(KEY_PEER_PERCENT),
                charging = prefs.getBoolean(KEY_PEER_CHARGING, false),
                updatedAtMs = prefs.getLong(KEY_PEER_UPDATED_AT, 0L),
            ),
        )
    }

    fun updateLocal(context: Context, name: String, percent: Int, charging: Boolean) {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_LOCAL_NAME, cleanName(name, context.getString(R.string.battery_widget_phone_label)))
            .putInt(KEY_LOCAL_PERCENT, percent.coerceIn(0, 100))
            .putBoolean(KEY_LOCAL_CHARGING, charging)
            .putLong(KEY_LOCAL_UPDATED_AT, System.currentTimeMillis())
            .apply()
    }

    fun updateLocalName(context: Context, name: String) {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_LOCAL_NAME, cleanName(name, context.getString(R.string.battery_widget_phone_label)))
            .apply()
    }

    fun updatePeer(context: Context, name: String, percent: Int, charging: Boolean) {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_PEER_NAME, cleanName(name, context.getString(R.string.battery_widget_mac_fallback)))
            .putInt(KEY_PEER_PERCENT, percent.coerceIn(0, 100))
            .putBoolean(KEY_PEER_CHARGING, charging)
            .putLong(KEY_PEER_UPDATED_AT, System.currentTimeMillis())
            .apply()
    }

    fun updatePeerName(context: Context, name: String) {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_PEER_NAME, cleanName(name, context.getString(R.string.battery_widget_mac_fallback)))
            .apply()
    }

    fun clearPeer(context: Context) {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_PEER_NAME)
            .remove(KEY_PEER_PERCENT)
            .remove(KEY_PEER_CHARGING)
            .remove(KEY_PEER_UPDATED_AT)
            .apply()
    }

    private fun android.content.SharedPreferences.percentOrNull(key: String): Int? =
        if (contains(key)) getInt(key, -1).takeIf { it in 0..100 } else null

    private fun cleanName(value: String, fallback: String): String =
        value.trim().ifBlank { fallback }.take(24)
}

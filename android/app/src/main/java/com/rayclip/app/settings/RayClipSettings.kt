package com.rayclip.app.settings

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import java.util.UUID

object RayClipSettings {
    private const val PREFS_NAME = "rayclip_prefs"
    private const val KEY_DEVICE_ID = "device_id"
    private const val KEY_DEVICE_NAME = "device_name"
    private const val KEY_SYNC_ENABLED = "sync_enabled"
    private const val KEY_BUBBLE_ENABLED = "bubble_enabled"
    private const val KEY_BUBBLE_SNOOZE_UNTIL = "bubble_snooze_until"
    private const val KEY_BUBBLE_SNOOZE_MINUTES = "bubble_snooze_minutes"
    private const val KEY_SCREENSHOT_MODE = "screenshot_mode"
    private const val KEY_LAST_SCREENSHOT_ID = "last_screenshot_id"
    private const val KEY_ONBOARDING_SEEN = "onboarding_seen"

    /** OFF = ignore screenshots, ONE_TAP = notify with Send, AUTO = send silently. */
    const val SCREENSHOT_OFF = "off"
    const val SCREENSHOT_ONE_TAP = "one_tap"
    const val SCREENSHOT_AUTO = "auto"
    const val MAX_DEVICE_NAME_LENGTH = 20

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun getDeviceId(context: Context): String {
        val p = prefs(context)
        val existing = p.getString(KEY_DEVICE_ID, "").orEmpty()
        if (existing.isNotEmpty()) return existing
        val generated = "android-" + UUID.randomUUID().toString().substring(0, 8)
        p.edit().putString(KEY_DEVICE_ID, generated).apply()
        return generated
    }

    fun getDeviceName(context: Context): String {
        val saved = prefs(context).getString(KEY_DEVICE_NAME, "").orEmpty()
        return if (saved.isNotEmpty()) saved else Build.MODEL
    }

    fun setDeviceName(context: Context, value: String) {
        prefs(context).edit()
            .putString(KEY_DEVICE_NAME, value.trim().take(MAX_DEVICE_NAME_LENGTH))
            .apply()
    }

    fun isSyncEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_SYNC_ENABLED, true)

    fun setSyncEnabled(context: Context, value: Boolean) {
        prefs(context).edit().putBoolean(KEY_SYNC_ENABLED, value).apply()
    }

    fun isBubbleEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_BUBBLE_ENABLED, true)

    fun setBubbleEnabled(context: Context, value: Boolean) {
        prefs(context).edit().putBoolean(KEY_BUBBLE_ENABLED, value).apply()
    }

    /** Epoch millis until which the floating bubble is snoozed (0 = not snoozed). */
    fun getBubbleSnoozeUntil(context: Context): Long =
        prefs(context).getLong(KEY_BUBBLE_SNOOZE_UNTIL, 0L)

    fun setBubbleSnoozeUntil(context: Context, value: Long) {
        prefs(context).edit().putLong(KEY_BUBBLE_SNOOZE_UNTIL, value).apply()
    }

    /**
     * Raw stored snooze length in minutes (or [com.rayclip.app.BubbleSnooze.UNTIL_RESUMED]).
     * Use [com.rayclip.app.BubbleSnooze.durationMinutes] to read a validated value.
     */
    fun getBubbleSnoozeMinutes(context: Context, default: Int): Int =
        prefs(context).getInt(KEY_BUBBLE_SNOOZE_MINUTES, default)

    fun setBubbleSnoozeMinutes(context: Context, value: Int) {
        prefs(context).edit().putInt(KEY_BUBBLE_SNOOZE_MINUTES, value).apply()
    }

    fun getScreenshotMode(context: Context): String =
        prefs(context).getString(KEY_SCREENSHOT_MODE, SCREENSHOT_OFF).orEmpty()

    fun setScreenshotMode(context: Context, value: String) {
        prefs(context).edit().putString(KEY_SCREENSHOT_MODE, value).apply()
    }

    /** Highest MediaStore image id already handled, so we never resend on restart. */
    fun getLastScreenshotId(context: Context): Long =
        prefs(context).getLong(KEY_LAST_SCREENSHOT_ID, 0L)

    fun setLastScreenshotId(context: Context, value: Long) {
        prefs(context).edit().putLong(KEY_LAST_SCREENSHOT_ID, value).apply()
    }

    fun isOnboardingSeen(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ONBOARDING_SEEN, false)

    fun setOnboardingSeen(context: Context, value: Boolean) {
        prefs(context).edit().putBoolean(KEY_ONBOARDING_SEEN, value).apply()
    }
}

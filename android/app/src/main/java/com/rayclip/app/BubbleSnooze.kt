package com.rayclip.app

import android.content.Context
import android.text.format.DateUtils
import com.rayclip.app.remoteui.uiQuantity
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.RayClipSettings

/**
 * User-configurable snooze length for the floating bubble.
 *
 * The chosen length is stored in minutes; the active snooze is stored as an
 * absolute "snoozed until" epoch time ([RayClipSettings.getBubbleSnoozeUntil]).
 * An indefinite snooze ("until I bring it back") is stored as [INDEFINITE_UNTIL],
 * so the existing `now < until` checks keep working unchanged.
 */
object BubbleSnooze {

    /** Sentinel minutes value: stay hidden until the user brings the bubble back. */
    const val UNTIL_RESUMED = -1

    const val DEFAULT_MINUTES = 10

    /** Stored snooze-until value for an indefinite snooze. */
    const val INDEFINITE_UNTIL = Long.MAX_VALUE

    /** Preset choices offered in the picker, in display order (a "Custom…" entry follows). */
    val OPTIONS_MINUTES = intArrayOf(5, 10, 15, 30, 60, 120, 240, 480, UNTIL_RESUMED)

    /** Bounds for a user-typed custom snooze (7 days max). */
    const val MIN_CUSTOM_MINUTES = 1
    const val MAX_CUSTOM_MINUTES = 7 * 24 * 60

    fun isValidMinutes(minutes: Int): Boolean =
        isIndefinite(minutes) || minutes in MIN_CUSTOM_MINUTES..MAX_CUSTOM_MINUTES

    /** True when [minutes] was typed in rather than picked from [OPTIONS_MINUTES]. */
    fun isCustom(minutes: Int): Boolean = minutes !in OPTIONS_MINUTES

    /** Slider stop for [minutes]: its own index for a preset, else the closest finite preset. */
    fun nearestPresetIndex(minutes: Int): Int {
        val exact = OPTIONS_MINUTES.indexOf(minutes)
        if (exact >= 0) return exact
        return OPTIONS_MINUTES.indices
            .filter { !isIndefinite(OPTIONS_MINUTES[it]) }
            .minByOrNull { kotlin.math.abs(OPTIONS_MINUTES[it] - minutes) } ?: 0
    }

    /** The configured snooze length, falling back to the default if the stored value is invalid. */
    fun durationMinutes(context: Context): Int {
        val stored = RayClipSettings.getBubbleSnoozeMinutes(context, DEFAULT_MINUTES)
        return if (isValidMinutes(stored)) stored else DEFAULT_MINUTES
    }

    fun isIndefinite(minutes: Int): Boolean = minutes == UNTIL_RESUMED

    fun isIndefiniteUntil(until: Long): Boolean = until == INDEFINITE_UNTIL

    /** Epoch millis the bubble should come back at for a snooze of [minutes] starting [nowMs]. */
    fun snoozeUntil(minutes: Int, nowMs: Long): Long =
        if (isIndefinite(minutes)) INDEFINITE_UNTIL else nowMs + minutes * 60_000L

    /** "5 min", "1 hour", "1 hour 30 min", "8 hours", or "Until I bring it back". */
    fun durationLabel(context: Context, minutes: Int): String {
        if (isIndefinite(minutes)) return context.uiText(R.string.snooze_until_resumed)
        if (minutes < 60) return context.uiQuantity(R.plurals.snooze_minutes, minutes, minutes)
        val hours = minutes / 60
        val rest = minutes % 60
        val hoursLabel = context.uiQuantity(R.plurals.snooze_hours, hours, hours)
        if (rest == 0) return hoursLabel
        return context.uiText(
            R.string.snooze_hours_minutes,
            hoursLabel,
            context.uiQuantity(R.plurals.snooze_minutes, rest, rest),
        )
    }

    /**
     * Wall-clock time the bubble returns: "3:45 PM" today, "Tue 1:10 AM" within
     * the next few days, or "Dec 6, 3:45 PM" further out (so a 7-day snooze
     * isn't confused with today's weekday).
     */
    fun returnTimeLabel(context: Context, until: Long): String {
        var flags = DateUtils.FORMAT_SHOW_TIME
        if (!DateUtils.isToday(until)) {
            val far = until - System.currentTimeMillis() > 6 * DateUtils.DAY_IN_MILLIS
            flags = flags or if (far) {
                DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH or DateUtils.FORMAT_NO_YEAR
            } else {
                DateUtils.FORMAT_SHOW_WEEKDAY or DateUtils.FORMAT_ABBREV_WEEKDAY
            }
        }
        return DateUtils.formatDateTime(context, until, flags)
    }
}

package com.rayclip.app.remoteui

import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/**
 * App-wide colours, corners and spacing. The defaults mirror res/values/colors.xml and styles.xml,
 * so an untouched theme needs no work at runtime.
 */
data class UiTheme(
    val colors: Map<String, Int> = emptyMap(),
    val cardCorner: Int = 24,
    val buttonCorner: Int = 18,
    val iconCorner: Int = 12,
    val gap: Int = 12,
    val side: Int = 16,
    val cardPadding: Int = 16,
    val font: String = "default",
    /** Percent of the normal text size. */
    val textScale: Int = 100,
) {
    val isDefault: Boolean get() = this == DEFAULT

    fun color(name: String): Int = colors[name] ?: DEFAULT_COLORS.getValue(name)

    /** Resolves "#RRGGBB", "#AARRGGBB" or a theme colour name. */
    fun resolve(token: String): Int = parseHex(token) ?: color(token)

    /** Colour pairs that would be hard to read. */
    fun contrastIssues(): List<String> = listOf(
        "text" to "background",
        "text" to "surface",
        "textSecondary" to "surface",
        "textMuted" to "surface",
        "onPrimary" to "primary",
    ).mapNotNull { (front, back) ->
        val ratio = contrast(color(front), color(back))
        if (ratio >= MIN_CONTRAST) null
        else "\"$front\" on \"$back\" is hard to read (contrast %.1f, aim for 4.5)".format(ratio)
    }

    companion object {
        val DEFAULT = UiTheme()
        /** JSON font names and the Android families behind them. */
        val FONTS: Map<String, String> = mapOf(
            "default" to "sans-serif",
            "condensed" to "sans-serif-condensed",
            "serif" to "serif",
            "mono" to "monospace",
            "casual" to "casual",
        )
        private const val MIN_CONTRAST = 4.5
        private val HEX = Regex("#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})")

        val DEFAULT_COLORS: Map<String, Int> = mapOf(
            "background" to 0xFFF6F6F6.toInt(),
            "surface" to 0xFFFFFFFF.toInt(),
            "fill" to 0xFFF4F4F5.toInt(),
            "line" to 0xFFE7E7EA.toInt(),
            "text" to 0xFF0A0A0A.toInt(),
            "textSecondary" to 0xFF52525B.toInt(),
            "textMuted" to 0xFF656569.toInt(),
            "primary" to 0xFF0A0A0A.toInt(),
            "onPrimary" to 0xFFFFFFFF.toInt(),
            "onPrimaryMuted" to 0xFFA1A1AA.toInt(),
            "error" to 0xFFDC2626.toInt(),
            "success" to 0xFF16A34A.toInt(),
            "warning" to 0xFFD97706.toInt(),
        )

        fun parseHex(value: String): Int? {
            if (!HEX.matches(value)) return null
            val number = value.drop(1).toLong(16)
            return (if (value.length == 7) number or 0xFF000000 else number).toInt()
        }

        fun luminance(color: Int): Double {
            fun channel(shift: Int): Double {
                val value = (color shr shift and 0xFF) / 255.0
                return if (value <= 0.03928) value / 12.92 else ((value + 0.055) / 1.055).pow(2.4)
            }
            return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        }

        private fun contrast(a: Int, b: Int): Double {
            val first = luminance(a)
            val second = luminance(b)
            return (max(first, second) + 0.05) / (min(first, second) + 0.05)
        }
    }
}

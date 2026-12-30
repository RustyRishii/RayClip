package com.rayclip.app.remoteui

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.core.graphics.ColorUtils
import androidx.core.view.WindowCompat
import com.google.android.material.button.MaterialButton
import com.google.android.material.button.MaterialButtonToggleGroup
import com.google.android.material.card.MaterialCardView
import com.google.android.material.materialswitch.MaterialSwitch
import com.google.android.material.progressindicator.CircularProgressIndicator
import com.google.android.material.slider.Slider
import com.google.android.material.textfield.TextInputLayout
import com.rayclip.app.R

/**
 * Recolours views inflated from XML. Each view's original colours are matched to theme names once
 * and remembered, so a theme can be changed or removed at any time.
 */
object ThemeApplier {

    private class Original(
        val text: String?,
        val tint: String?,
        val background: String?,
        val corner: Float,
        /** Text that fades when disabled, such as a locked input field. */
        val fades: Boolean = false,
    )

    private class OriginalText(val size: Float, val bold: Boolean, val mono: Boolean)

    fun typeface(theme: UiTheme, bold: Boolean): Typeface = Typeface.create(
        UiTheme.FONTS.getValue(theme.font), if (bold) Typeface.BOLD else Typeface.NORMAL
    )

    fun applyFont(view: TextView, theme: UiTheme) {
        val original = view.getTag(R.id.remote_ui_original_text) as? OriginalText
        val default = UiTheme.DEFAULT
        if (original == null && theme.font == default.font && theme.textScale == default.textScale) return
        val from = original ?: OriginalText(
            view.textSize,
            view.typeface?.isBold == true,
            view.typeface == Typeface.create(Typeface.MONOSPACE, view.typeface?.style ?: 0),
        ).also { view.setTag(R.id.remote_ui_original_text, it) }
        // Pairing codes stay monospaced so their digits line up.
        if (!from.mono) view.typeface = typeface(theme, from.bold)
        view.setTextSize(TypedValue.COMPLEX_UNIT_PX, from.size * theme.textScale / 100f)
    }

    fun apply(view: View, theme: UiTheme) {
        if (theme.isDefault && view.getTag(R.id.remote_ui_original) == null) return
        visit(view, theme)
    }

    private fun visit(view: View, theme: UiTheme) {
        val original = view.getTag(R.id.remote_ui_original) as? Original
            ?: capture(view).also { view.setTag(R.id.remote_ui_original, it) }
        val density = view.resources.displayMetrics.density
        fun list(name: String) = ColorStateList.valueOf(theme.color(name))

        if (view is TextView) applyFont(view, theme)
        when (view) {
            is Slider -> {
                view.thumbTintList = list("primary")
                view.trackActiveTintList = list("primary")
                view.trackInactiveTintList = list("line")
            }
            is CircularProgressIndicator -> view.setIndicatorColor(theme.color("primary"))
            is MaterialSwitch -> {
                view.thumbTintList = checked(theme.color("onPrimary"), theme.color("textMuted"))
                view.trackTintList = checked(theme.color("primary"), theme.color("fill"))
                view.trackDecorationTintList = checked(theme.color("primary"), theme.color("textMuted"))
            }
            is MaterialButton -> {
                original.background?.let { view.backgroundTintList = list(it) }
                original.tint?.let { view.iconTint = list(it) }
                original.text?.let { view.setTextColor(theme.color(it)) }
                if (view.parent !is MaterialButtonToggleGroup) {
                    // Smaller buttons keep the same proportion to the standard one.
                    view.cornerRadius =
                        (original.corner * theme.buttonCorner / UiTheme.DEFAULT.buttonCorner).toInt()
                }
            }
            is MaterialCardView -> {
                original.background?.let { view.setCardBackgroundColor(theme.color(it)) }
                view.radius = original.corner * theme.cardCorner / UiTheme.DEFAULT.cardCorner
            }
            is TextInputLayout -> {
                view.boxStrokeColor = theme.color("primary")
                view.hintTextColor = list("text")
                view.setStartIconTintList(list("textMuted"))
                if (view.boxBackgroundMode == TextInputLayout.BOX_BACKGROUND_FILLED) {
                    view.boxBackgroundColor = theme.color("surface")
                }
            }
            is TextView -> original.text?.let {
                if (original.fades) view.setTextColor(fading(theme.color(it)))
                else view.setTextColor(theme.color(it))
            }
            is ImageView -> original.tint?.let { view.imageTintList = list(it) }
        }

        val shape = view.background as? GradientDrawable
        if (shape != null && original.background != null) {
            shape.mutate()
            shape.setColor(theme.color(original.background))
            when (original.corner) {
                UiTheme.DEFAULT.cardCorner * density -> shape.cornerRadius = theme.cardCorner * density
                UiTheme.DEFAULT.iconCorner * density -> shape.cornerRadius = theme.iconCorner * density
            }
        }
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) visit(view.getChildAt(index), theme)
        }
    }

    private fun capture(view: View): Original {
        val shape = view.background as? GradientDrawable
        return when (view) {
            is MaterialButton -> Original(
                text = front(view.textColors),
                tint = front(view.iconTint),
                background = back(view.backgroundTintList),
                corner = view.cornerRadius.toFloat(),
            )
            is MaterialCardView -> Original(null, null, back(view.cardBackgroundColor), view.radius)
            is TextView -> Original(
                front(view.textColors), null, back(shape?.color), shape?.cornerRadius ?: 0f,
                fades = view.textColors.isStateful,
            )
            is ImageView -> Original(
                null, front(view.imageTintList), back(shape?.color), shape?.cornerRadius ?: 0f
            )
            else -> Original(null, null, back(shape?.color), shape?.cornerRadius ?: 0f)
        }
    }

    // White and black each have two names, so text and backgrounds are looked up separately.
    private fun front(colors: ColorStateList?) = match(
        colors, "text", "textSecondary", "textMuted", "onPrimary", "onPrimaryMuted", "error"
    )

    private fun back(colors: ColorStateList?) =
        match(colors, "primary", "surface", "fill", "line", "background", "error")

    private fun match(colors: ColorStateList?, vararg names: String): String? =
        colors?.let { names.firstOrNull { name -> UiTheme.DEFAULT_COLORS[name] == it.defaultColor } }

    private fun fading(color: Int) = ColorStateList(
        arrayOf(intArrayOf(-android.R.attr.state_enabled), intArrayOf()),
        intArrayOf(ColorUtils.setAlphaComponent(color, 97), color),
    )

    private fun checked(on: Int, off: Int) = ColorStateList(
        arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
        intArrayOf(on, off),
    )
}

/** Colours the status and navigation bars, with dark or light icons to suit. */
@Suppress("DEPRECATION")
internal fun Activity.tintSystemBars(theme: UiTheme, navigationBar: String) {
    val status = theme.color("background")
    val navigation = theme.color(navigationBar)
    window.statusBarColor = status
    window.navigationBarColor = navigation
    WindowCompat.getInsetsController(window, window.decorView).apply {
        isAppearanceLightStatusBars = UiTheme.luminance(status) > 0.4
        isAppearanceLightNavigationBars = UiTheme.luminance(navigation) > 0.4
    }
}

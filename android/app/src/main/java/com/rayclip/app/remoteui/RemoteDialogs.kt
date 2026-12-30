package com.rayclip.app.remoteui

import android.app.Dialog
import android.app.Notification
import android.content.Context
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.InsetDrawable
import android.view.View
import android.widget.LinearLayout
import androidx.core.view.doOnPreDraw
import androidx.core.widget.NestedScrollView
import com.google.android.material.R as MaterialR
import com.google.android.material.bottomsheet.BottomSheetDialog

/** Gives an already shown dialog the published wording, colours, font and corners. */
fun Dialog.applyRemoteStyle() {
    val decor = window?.decorView ?: return
    val theme = RemoteUi.current.theme
    TextApplier.apply(decor)
    if (theme.isDefault) return
    window?.setBackgroundDrawable(
        InsetDrawable(
            GradientDrawable().apply {
                setColor(theme.color("surface"))
                cornerRadius = decor.dp(theme.cardCorner).toFloat()
            },
            decor.dp(24),
        )
    )
    ThemeApplier.apply(decor, theme)
}

/** Slides a JSON screen up from the bottom. */
class RemoteSheet(context: Context, private val screenId: String, onClick: (UiClick) -> Unit) {
    private val dialog = BottomSheetDialog(context)
    private val theme = RemoteUi.current.theme
    private val factory = UiViewFactory(theme) { click ->
        // Changing a value keeps the sheet open; going somewhere closes it.
        val stays = (listOf(click) + click.also).all {
            it.action == UiAction.SET || it.action == UiAction.SHOW_MESSAGE || it.action == UiAction.COPY_TEXT
        }
        if (!stays) dialog.dismiss()
        if (click.action != UiAction.CLOSE) onClick(click)
        else click.also.forEach(onClick)
    }
    private val content = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(theme.side + 4), dp(24), dp(theme.side + 4), dp(32))
    }
    private var shown: List<UiNode> = emptyList()
    private val onMemoryChanged = { render() }

    fun show() {
        if (RemoteUi.customScreen(screenId) == null) return
        render()
        dialog.setContentView(NestedScrollView(dialog.context).apply { addView(content) })
        UiMemory.addListener(onMemoryChanged)
        dialog.setOnDismissListener { UiMemory.removeListener(onMemoryChanged) }
        dialog.show()
        // Material sets its own background during the first layout, so ours goes on just after.
        dialog.findViewById<View>(MaterialR.id.design_bottom_sheet)?.apply {
            doOnPreDraw {
                backgroundTintList = null
                background = sheetBackground()
            }
        }
    }

    private fun render() {
        val screen = RemoteUi.customScreen(screenId) ?: return
        val title = screen.title?.let {
            listOf(UiNode.Text(it, "title", null, null, centered = false, textColor = null, marginTop = null))
        }.orEmpty()
        val nodes = UiMemory.resolve(title + screen.content)
        if (nodes == shown) return
        shown = nodes
        factory.fill(content, nodes)
    }

    private fun sheetBackground(): Drawable {
        val corner = content.dp(theme.cardCorner).toFloat()
        if (corner == 0f) return ColorDrawable(theme.color("background"))
        return GradientDrawable().apply {
            setColor(theme.color("background"))
            cornerRadii = floatArrayOf(corner, corner, corner, corner, 0f, 0f, 0f, 0f)
        }
    }
}

/** Uses the published primary colour for the icon and buttons, once a theme is set. */
fun Notification.Builder.tinted(): Notification.Builder = apply {
    val theme = RemoteUi.current.theme
    if (!theme.isDefault) setColor(theme.color("primary"))
}

package com.rayclip.app.remoteui

import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.widget.EditText
import android.widget.TextView
import androidx.annotation.PluralsRes
import androidx.annotation.StringRes
import androidx.recyclerview.widget.RecyclerView
import com.google.android.material.textfield.TextInputLayout
import com.rayclip.app.R

/** Like getString, but uses the published wording when there is one. */
fun Context.uiText(@StringRes id: Int, vararg args: Any): String {
    val remote = RemoteUi.text(id)?.other
    return when {
        remote == null -> if (args.isEmpty()) getString(id) else getString(id, *args)
        args.isEmpty() -> remote
        // The parser has already checked the placeholders; this is a last line of defence.
        else -> runCatching { String.format(resources.configuration.locales[0], remote, *args) }
            .getOrElse { getString(id, *args) }
    }
}

/** Like getQuantityString, but uses the published wording when there is one. */
fun Context.uiQuantity(@PluralsRes id: Int, count: Int, vararg args: Any): String {
    val remote = RemoteUi.text(id) ?: return resources.getQuantityString(id, count, *args)
    val text = if (count == 1) remote.one else remote.other
    return runCatching { String.format(resources.configuration.locales[0], text, *args) }
        .getOrElse { resources.getQuantityString(id, count, *args) }
}

/**
 * Rewords text that layout files set. A view is only touched while it still shows the wording it was
 * given here or in the layout, so labels the app updates itself are left alone.
 */
object TextApplier {
    private class Applied(val id: Int, var last: String)

    private var originals: Map<String, Int>? = null

    fun apply(view: View) {
        if (!RemoteUi.hasTexts && view.getTag(R.id.remote_ui_reworded) == null) return
        view.setTag(R.id.remote_ui_reworded, true)
        visit(view)
    }

    private fun visit(view: View) {
        if (view is TextView) {
            if (view !is EditText) reword(view, R.id.remote_ui_text, view.text) { view.text = it }
            reword(view, R.id.remote_ui_hint, view.hint) { view.hint = it }
        }
        if (view is TextInputLayout) {
            reword(view, R.id.remote_ui_hint, view.hint) { view.hint = it }
            reword(view, R.id.remote_ui_text, view.suffixText) { view.suffixText = it }
        }
        reword(view, R.id.remote_ui_description, view.contentDescription) { view.contentDescription = it }
        // List rows show the user's own clips, which could happen to match a built-in text.
        if (view is ViewGroup && view !is RecyclerView) {
            for (index in 0 until view.childCount) visit(view.getChildAt(index))
        }
    }

    private fun reword(view: View, slot: Int, current: CharSequence?, set: (String) -> Unit) {
        val text = current?.toString()?.takeIf { it.isNotEmpty() } ?: return
        val applied = (view.getTag(slot) as? Applied)?.takeIf { it.last == text }
            ?: originals(view.context)[text]?.let { Applied(it, text) }
            ?: return
        val next = view.context.uiText(applied.id)
        if (next != text) set(next)
        applied.last = next
        view.setTag(slot, applied)
    }

    private fun originals(context: Context): Map<String, Int> = originals
        ?: UiStrings.IN_LAYOUTS.map { UiStrings.ALL.getValue(it).id }
            .associateBy { context.getString(it) }
            .also { originals = it }
}

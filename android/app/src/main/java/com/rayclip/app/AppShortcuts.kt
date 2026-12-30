package com.rayclip.app

import android.content.Context
import android.util.Log
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import com.rayclip.app.remoteui.uiText

/**
 * Launcher shortcut: long-press the Rayclip icon → "Send clip".
 *
 * Published dynamically (not via res/xml/shortcuts.xml) so the target intent is
 * built from the real package name — static shortcuts hard-code the package,
 * which breaks the `.debug` build. Re-publishing on every app open is cheap,
 * idempotent, and keeps the label in sync with the current locale.
 */
object AppShortcuts {
    private const val TAG = "RayclipShortcuts"
    const val ID_SEND_CLIPBOARD = "send_clipboard"

    /** Tell the launcher the shortcut was used, so it can rank it. */
    fun reportSendUsed(context: Context) {
        try {
            ShortcutManagerCompat.reportShortcutUsed(context, ID_SEND_CLIPBOARD)
        } catch (e: Exception) {
            Log.w(TAG, "Couldn't report shortcut usage", e)
        }
    }

    fun publish(context: Context) {
        try {
            val shortcut = ShortcutInfoCompat.Builder(context, ID_SEND_CLIPBOARD)
                .setShortLabel(context.uiText(R.string.shortcut_send_short))
                .setLongLabel(context.uiText(R.string.shortcut_send_long))
                .setIcon(IconCompat.createWithResource(context, R.drawable.ic_shortcut_send))
                .setIntent(SendClipActivity.intent(context, SendClipActivity.SOURCE_APP_SHORTCUT))
                .build()
            ShortcutManagerCompat.setDynamicShortcuts(context, listOf(shortcut))
        } catch (e: Exception) {
            // Rate limiting / launcher quirks must never break app start.
            Log.w(TAG, "Couldn't publish launcher shortcut", e)
        }
    }
}

package com.rayclip.app

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore

/**
 * Invisible trampoline launched by a tap on the floating bubble, the in-app
 * "Send to Mac" button, the Quick Settings tile, or the launcher shortcut.
 *
 * An Activity gains window focus the instant it resumes — and a focused window
 * is one of the few roles Android lets read the clipboard. So we wait for
 * focus, read the clip, encrypt it, POST it, and finish. The user only sees the
 * "Clipboard sent" toast.
 */
class SendClipActivity : Activity() {

    private var handled = false

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && !handled) {
            handled = true
            sendClipboardAndFinish()
        }
    }

    private fun sendClipboardAndFinish() {
        val app = applicationContext
        val pairing = PairStore.load(this)
        val text = readClipboard()
        val source = intent.getStringExtra(EXTRA_SOURCE) ?: SOURCE_BUBBLE
        // Only the bubble shows a result animation. Tile/shortcut sends can
        // complete after we're backgrounded, where poking the foreground
        // service isn't guaranteed to be allowed — so leave it alone for those.
        val flashBubble = source == SOURCE_BUBBLE || source == SOURCE_IN_APP
        if (source == SOURCE_APP_SHORTCUT) AppShortcuts.reportSendUsed(app)
        if (!text.isNullOrEmpty()) {
            ClipboardHistory.add(app, text, ClipboardHistory.SOURCE_ANDROID)
        }
        when {
            pairing == null -> toast(app, uiText(R.string.toast_not_paired))
            text.isNullOrEmpty() -> toast(app, uiText(R.string.toast_clipboard_empty))
            else -> {
                toast(app, uiText(R.string.toast_sending))
                ClipboardTextSender.send(
                    app,
                    text,
                    pairing,
                    source = source,
                ) { result ->
                    when (result) {
                        ClipboardTextSender.Result.DELIVERED -> {
                            toast(app, uiText(R.string.toast_sent))
                            if (flashBubble) ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_OK)
                        }
                        ClipboardTextSender.Result.SAVED_OFFLINE -> {
                            toast(app, uiText(R.string.toast_sent_offline))
                            if (flashBubble) ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_WARN)
                        }
                        ClipboardTextSender.Result.FAILED -> {
                            toast(app, uiText(R.string.toast_send_failed))
                            if (flashBubble) ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_FAIL)
                        }
                    }
                }
            }
        }
        finish()
    }

    private fun readClipboard(): String? = try {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        if (!cm.hasPrimaryClip()) null
        else cm.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()
    } catch (e: Exception) {
        null
    }

    private fun toast(ctx: Context, msg: String) {
        Toast.makeText(ctx, msg, Toast.LENGTH_SHORT).show()
    }

    companion object {
        const val EXTRA_SOURCE = "source"
        const val SOURCE_BUBBLE = "bubble"
        const val SOURCE_IN_APP = "in_app"
        const val SOURCE_QS_TILE = "qs_tile"
        const val SOURCE_APP_SHORTCUT = "app_shortcut"

        /** Intent action for the launcher shortcut (shortcut intents must carry an action). */
        const val ACTION_SEND_CLIPBOARD = "com.rayclip.app.action.SEND_CLIPBOARD"

        fun intent(context: Context, source: String): Intent =
            Intent(context, SendClipActivity::class.java)
                .setAction(ACTION_SEND_CLIPBOARD)
                .putExtra(EXTRA_SOURCE, source)
    }
}

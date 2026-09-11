package com.rayclip.app

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.os.Bundle
import android.widget.Toast
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore

/**
 * Invisible trampoline launched by a tap on the floating bubble.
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
        if (!text.isNullOrEmpty()) {
            ClipboardHistory.add(app, text, ClipboardHistory.SOURCE_ANDROID)
        }
        when {
            pairing == null -> toast(app, getString(R.string.toast_not_paired))
            text.isNullOrEmpty() -> toast(app, getString(R.string.toast_clipboard_empty))
            else -> {
                toast(app, getString(R.string.toast_sending))
                ClipboardTextSender.send(
                    app,
                    text,
                    pairing,
                    source = intent.getStringExtra(EXTRA_SOURCE) ?: "bubble",
                ) { result ->
                    when (result) {
                        ClipboardTextSender.Result.DELIVERED -> {
                            toast(app, getString(R.string.toast_sent))
                            ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_OK)
                        }
                        ClipboardTextSender.Result.SAVED_OFFLINE -> {
                            toast(app, getString(R.string.toast_sent_offline))
                            ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_WARN)
                        }
                        ClipboardTextSender.Result.FAILED -> {
                            toast(app, getString(R.string.toast_send_failed))
                            ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_FAIL)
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
    }
}

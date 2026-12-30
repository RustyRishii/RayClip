package com.rayclip.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore

/**
 * Handles ACTION_PROCESS_TEXT: select text anywhere → "Rayclip" appears in the
 * floating toolbar → tap. The selected text arrives in the intent (no clipboard
 * read needed); we encrypt it and POST it.
 */
class ProcessTextActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val app = applicationContext
        val selected = intent
            ?.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
            ?.toString()
            .orEmpty()
        val pairing = PairStore.load(this)
        if (selected.isNotEmpty()) {
            ClipboardHistory.add(app, selected, ClipboardHistory.SOURCE_ANDROID)
        }

        when {
            pairing == null -> toast(app, uiText(R.string.toast_not_paired))
            selected.isEmpty() -> toast(app, uiText(R.string.toast_nothing_selected))
            else -> {
                toast(app, uiText(R.string.toast_sending))
                ClipboardTextSender.send(app, selected, pairing, source = "process_text") { result ->
                    val message = when (result) {
                        ClipboardTextSender.Result.DELIVERED -> R.string.toast_sent
                        ClipboardTextSender.Result.SAVED_OFFLINE -> R.string.toast_sent_offline
                        ClipboardTextSender.Result.FAILED -> R.string.toast_send_failed
                    }
                    toast(app, uiText(message))
                }
            }
        }
        finish()
    }

    private fun toast(ctx: Context, msg: String) {
        Toast.makeText(ctx, msg, Toast.LENGTH_SHORT).show()
    }
}

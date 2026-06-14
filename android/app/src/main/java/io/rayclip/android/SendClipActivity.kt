package io.rayclip.android

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import io.rayclip.android.api.RayClipApi
import io.rayclip.android.settings.PairStore
import io.rayclip.android.settings.RayClipSettings
import io.rayclip.android.util.RayClipCrypto
import io.rayclip.android.util.RayClipSoundPlayer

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
        when {
            pairing == null -> toast(app, getString(R.string.toast_not_paired))
            else -> {
                val text = readClipboard()
                if (text.isNullOrEmpty()) {
                    toast(app, getString(R.string.toast_clipboard_empty))
                } else {
                    toast(app, getString(R.string.toast_sending))
                    LocalFileTransfer(app).sendClipboard(text) { deliveredLocally ->
                        if (deliveredLocally) {
                            Handler(Looper.getMainLooper()).post {
                                toast(app, getString(R.string.toast_sent))
                                RayClipSoundPlayer.play(app)
                                ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_OK)
                            }
                            return@sendClipboard
                        }
                        sendViaServer(app, text, pairing)
                    }
                }
            }
        }
        finish()
    }

    private fun sendViaServer(app: Context, text: String, pairing: io.rayclip.android.settings.Pairing) {
        val ciphertext = RayClipCrypto.encrypt(text, pairing.roomKey)
        if (ciphertext == null) {
            toast(app, getString(R.string.toast_send_failed))
            ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_FAIL)
            return
        }
        RayClipApi(app).postClip(
            roomId = pairing.roomId,
            roomToken = pairing.roomToken,
            ciphertext = ciphertext,
            sourceDeviceId = RayClipSettings.getDeviceId(app),
            sourceDeviceName = RayClipSettings.getDeviceName(app),
        ) { result ->
            Handler(Looper.getMainLooper()).post {
                result.fold(
                    onSuccess = { delivered ->
                        if (delivered > 0) {
                            toast(app, getString(R.string.toast_sent))
                            RayClipSoundPlayer.play(app)
                            ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_OK)
                        } else {
                            toast(app, getString(R.string.toast_sent_offline))
                            ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_WARN)
                        }
                    },
                    onFailure = {
                        toast(app, getString(R.string.toast_send_failed))
                        ClipboardSyncService.notifyBubble(app, ClipboardSyncService.RESULT_FAIL)
                    },
                )
            }
        }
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
}

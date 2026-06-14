package io.rayclip.android

import android.app.Activity
import android.content.Context
import android.content.Intent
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

        when {
            pairing == null -> toast(app, getString(R.string.toast_not_paired))
            selected.isEmpty() -> toast(app, getString(R.string.toast_nothing_selected))
            else -> {
                toast(app, getString(R.string.toast_sending))
                LocalFileTransfer(app).sendClipboard(selected) { deliveredLocally ->
                    if (deliveredLocally) {
                        Handler(Looper.getMainLooper()).post {
                            toast(app, getString(R.string.toast_sent))
                            RayClipSoundPlayer.play(app)
                        }
                        return@sendClipboard
                    }
                    sendViaServer(app, selected, pairing)
                }
            }
        }
        finish()
    }

    private fun sendViaServer(app: Context, selected: String, pairing: io.rayclip.android.settings.Pairing) {
        val ciphertext = RayClipCrypto.encrypt(selected, pairing.roomKey)
        if (ciphertext == null) {
            toast(app, getString(R.string.toast_send_failed))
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
                val msg = result.fold(
                    onSuccess = { if (it > 0) R.string.toast_sent else R.string.toast_sent_offline },
                    onFailure = { R.string.toast_send_failed },
                )
                toast(app, getString(msg))
                if (msg == R.string.toast_sent) {
                    RayClipSoundPlayer.play(app)
                }
            }
        }
    }

    private fun toast(ctx: Context, msg: String) {
        Toast.makeText(ctx, msg, Toast.LENGTH_SHORT).show()
    }
}

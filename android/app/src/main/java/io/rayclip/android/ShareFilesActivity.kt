package io.rayclip.android

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import io.rayclip.android.api.RayClipApi
import io.rayclip.android.settings.PairStore
import io.rayclip.android.settings.Pairing
import io.rayclip.android.settings.RayClipSettings
import io.rayclip.android.util.RayClipCrypto
import io.rayclip.android.util.RayClipSoundPlayer

/** Share-sheet target for Android -> Mac file, link, and text transfer. */
class ShareFilesActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (!PairStore.isPaired(this)) {
            Toast.makeText(this, getString(R.string.toast_not_paired), Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        val uris = extractUris(intent)
        if (uris.isNotEmpty()) {
            sendFiles(uris)
            finish()
            return
        }

        val sharedText = extractSharedText(intent)
        if (sharedText.isNullOrEmpty()) {
            Toast.makeText(this, getString(R.string.toast_nothing_selected), Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        sendSharedText(sharedText)
        finish()
    }

    private fun sendFiles(uris: List<Uri>) {
        val serviceIntent = Intent(this, ClipboardSyncService::class.java)
            .setAction(ClipboardSyncService.ACTION_SEND_FILES)
            .setType(intent.type ?: "*/*")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

        intent.clipData?.let { serviceIntent.clipData = it }
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            serviceIntent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
        } else {
            serviceIntent.putExtra(Intent.EXTRA_STREAM, uris.first())
        }
        uris.forEach { grantUriPermission(packageName, it, Intent.FLAG_GRANT_READ_URI_PERMISSION) }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(serviceIntent)
        } else {
            startService(serviceIntent)
        }
        val selectedCount = uris.take(MAX_FILES).size
        Toast.makeText(this,
            resources.getQuantityString(R.plurals.files_toast_sending, selectedCount, selectedCount),
            Toast.LENGTH_SHORT
        ).show()
    }

    private fun extractUris(intent: Intent?): List<Uri> {
        if (intent == null) return emptyList()
        val out = LinkedHashSet<Uri>()
        intent.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let(out::add)
        }
        @Suppress("DEPRECATION")
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.forEach(out::add)
        }
        @Suppress("DEPRECATION")
        intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let(out::add)
        return out.take(MAX_FILES)
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent == null) return null
        val parts = mutableListOf<String>()
        intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim()?.takeIf { it.isNotEmpty() }?.let(parts::add)
        intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?.let { text ->
                if (parts.none { it == text }) parts.add(text)
            }
        intent.getStringExtra(Intent.EXTRA_TITLE)?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?.let { title ->
                if (parts.isEmpty()) parts.add(title)
            }
        intent.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) {
                val item = clip.getItemAt(i)
                val text = item.text?.toString()?.trim()
                    ?: item.htmlText?.trim()
                    ?: runCatching { item.coerceToText(this)?.toString()?.trim() }.getOrNull()
                if (!text.isNullOrEmpty() && parts.none { it == text }) {
                    parts.add(text)
                }
            }
        }
        return parts.joinToString("\n").trim().takeIf { it.isNotEmpty() }
    }

    private fun sendSharedText(text: String) {
        val app = applicationContext
        val pairing = PairStore.load(this) ?: run {
            Toast.makeText(this, getString(R.string.toast_not_paired), Toast.LENGTH_SHORT).show()
            return
        }
        Toast.makeText(this, getString(R.string.toast_sending), Toast.LENGTH_SHORT).show()
        LocalFileTransfer(app).sendClipboard(text) { deliveredLocally ->
            if (deliveredLocally) {
                Handler(Looper.getMainLooper()).post {
                    Toast.makeText(app, app.getString(R.string.toast_sent), Toast.LENGTH_SHORT).show()
                    RayClipSoundPlayer.play(app)
                }
                return@sendClipboard
            }
            sendTextViaServer(app, text, pairing)
        }
    }

    private fun sendTextViaServer(app: Context, text: String, pairing: Pairing) {
        val ciphertext = RayClipCrypto.encrypt(text, pairing.roomKey)
        if (ciphertext == null) {
            Handler(Looper.getMainLooper()).post {
                Toast.makeText(app, app.getString(R.string.toast_send_failed), Toast.LENGTH_SHORT).show()
            }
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
                val message = result.fold(
                    onSuccess = { delivered ->
                        if (delivered > 0) R.string.toast_sent else R.string.toast_sent_offline
                    },
                    onFailure = { R.string.toast_send_failed },
                )
                Toast.makeText(app, app.getString(message), Toast.LENGTH_SHORT).show()
                if (message == R.string.toast_sent) {
                    RayClipSoundPlayer.play(app)
                }
            }
        }
    }

    private companion object {
        const val MAX_FILES = 25
    }
}

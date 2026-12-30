package com.rayclip.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import com.rayclip.app.remoteui.uiQuantity
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore

/** Share-sheet target for Android -> Mac file, link, and text transfer. */
class ShareFilesActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val uris = extractUris(intent)
        val sharedText = if (uris.isEmpty()) extractSharedText(intent) else null
        if (!sharedText.isNullOrEmpty()) {
            ClipboardHistory.add(applicationContext, sharedText, ClipboardHistory.SOURCE_ANDROID)
        }

        if (!PairStore.isPaired(this)) {
            Toast.makeText(this, uiText(R.string.toast_not_paired), Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        if (uris.isNotEmpty()) {
            sendFiles(uris)
            finish()
            return
        }

        if (sharedText.isNullOrEmpty()) {
            Toast.makeText(this, uiText(R.string.toast_nothing_selected), Toast.LENGTH_SHORT).show()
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
            uiQuantity(R.plurals.files_toast_sending, selectedCount, selectedCount),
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
            Toast.makeText(this, uiText(R.string.toast_not_paired), Toast.LENGTH_SHORT).show()
            return
        }
        Toast.makeText(this, uiText(R.string.toast_sending), Toast.LENGTH_SHORT).show()
        ClipboardTextSender.send(app, text, pairing, source = "share_sheet") { result ->
            val message = when (result) {
                ClipboardTextSender.Result.DELIVERED -> R.string.toast_sent
                ClipboardTextSender.Result.SAVED_OFFLINE -> R.string.toast_sent_offline
                ClipboardTextSender.Result.FAILED -> R.string.toast_send_failed
            }
            Toast.makeText(app, app.uiText(message), Toast.LENGTH_SHORT).show()
        }
    }

    private companion object {
        const val MAX_FILES = 25
    }
}

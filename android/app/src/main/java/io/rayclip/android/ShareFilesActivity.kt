package io.rayclip.android

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import io.rayclip.android.settings.PairStore

/** Share-sheet target for Android -> Mac file transfer. */
class ShareFilesActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (!PairStore.isPaired(this)) {
            Toast.makeText(this, getString(R.string.toast_not_paired), Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        val uris = extractUris(intent)
        if (uris.isEmpty()) {
            Toast.makeText(this, getString(R.string.files_toast_none), Toast.LENGTH_SHORT).show()
            finish()
            return
        }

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
        Toast.makeText(this,
            resources.getQuantityString(R.plurals.files_toast_sending, uris.take(5).size, uris.take(5).size),
            Toast.LENGTH_SHORT
        ).show()
        finish()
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
        return out.take(5)
    }
}

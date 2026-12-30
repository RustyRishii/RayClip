package com.rayclip.app.remoteui

import android.app.DownloadManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.DocumentsContract
import android.provider.Settings
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.rayclip.app.Analytics
import com.rayclip.app.PermissionsActivity
import com.rayclip.app.R
import com.rayclip.app.SendClipActivity
import com.rayclip.app.settings.PairStore

/**
 * Runs the actions JSON can trigger.
 *
 * @param openTab receives a [UiSchema] tab name
 * @param runFeature handles the actions that need the main screen
 * @param close leaves the current screen
 */
class UiActions(
    private val activity: AppCompatActivity,
    private val source: String,
    private val openTab: (String) -> Unit,
    private val runFeature: (UiAction) -> Unit,
    private val close: () -> Unit = {},
) {
    fun run(click: UiClick) {
        runOne(click)
        click.also.forEach(::runOne)
    }

    private fun runOne(click: UiClick) {
        when (click.action) {
            UiAction.SEND_CLIPBOARD -> sendClipboard()
            UiAction.OPEN_HOME -> openTab(UiSchema.HOME)
            UiAction.OPEN_FILES -> openTab(UiSchema.FILES)
            UiAction.OPEN_SETTINGS -> openTab(UiSchema.SETTINGS)
            UiAction.OPEN_DOWNLOADS -> openDownloads()
            UiAction.OPEN_PERMISSIONS ->
                activity.startActivity(Intent(activity, PermissionsActivity::class.java))
            UiAction.IGNORE_BATTERY -> requestIgnoreBattery()
            UiAction.GET_MAC -> openGetMac()
            UiAction.RATE_APP -> openPlayStoreListing()
            UiAction.SHARE_APP -> shareApp()
            UiAction.OPEN_URL -> click.target?.let(::openUrl)
            UiAction.OPEN_SCREEN -> click.target?.let { RemoteScreenActivity.open(activity, it) }
            UiAction.OPEN_SHEET -> click.target?.let { RemoteSheet(activity, it, ::run).show() }
            UiAction.CLOSE -> close()
            UiAction.SET -> UiMemory.set(click.target.orEmpty(), click.value.orEmpty(), click.save)
            UiAction.SHOW_MESSAGE ->
                Toast.makeText(activity, click.target.orEmpty(), Toast.LENGTH_SHORT).show()
            UiAction.COPY_TEXT -> {
                activity.getSystemService(ClipboardManager::class.java)
                    .setPrimaryClip(ClipData.newPlainText("Rayclip", click.target))
                toast(R.string.clipboard_history_copied)
            }
            UiAction.SCAN_QR, UiAction.ENTER_CODE, UiAction.TOGGLE_BUBBLE, UiAction.SHOW_BUBBLE,
            UiAction.CHOOSE_SNOOZE, UiAction.ADD_TILE, UiAction.CLEAR_CLIPS, UiAction.CLEAR_FILES,
            UiAction.UNPAIR -> runFeature(click.action)
        }
    }

    /**
     * Send whatever is on the clipboard right now. Delegates to SendClipActivity,
     * the focus-trampoline that's allowed to read the clipboard (Android 10+ only
     * lets a focused window read it), so the in-app button and the floating bubble
     * share one code path (local Wi-Fi → server fallback, toasts).
     */
    fun sendClipboard() {
        if (!PairStore.isPaired(activity)) {
            toast(R.string.toast_not_paired); return
        }
        activity.startActivity(Intent(activity, SendClipActivity::class.java).apply {
            putExtra(SendClipActivity.EXTRA_SOURCE, "in_app")
        })
    }

    private fun openDownloads() {
        val downloadsUri = DocumentsContract.buildDocumentUri(
            "com.android.externalstorage.documents",
            "primary:Download"
        )
        val folderIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(downloadsUri, DocumentsContract.Document.MIME_TYPE_DIR)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        runCatching { activity.startActivity(folderIntent) }
            .recoverCatching { activity.startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)) }
            .onFailure { toast(R.string.files_open_failed) }
    }

    @Suppress("BatteryLife")
    private fun requestIgnoreBattery() {
        val pm = activity.getSystemService(PowerManager::class.java)
        if (pm.isIgnoringBatteryOptimizations(activity.packageName)) {
            toast(R.string.battery_already_allowed); return
        }
        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = Uri.parse("package:${activity.packageName}")
        }
        try { activity.startActivity(intent) } catch (_: Exception) {
            activity.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    private fun openGetMac() {
        Analytics.track(
            Analytics.Event.SETTING_CHANGED,
            mapOf("setting" to "get_mac_clicked", "from" to source),
        )
        openUrl(activity.getString(R.string.get_mac_url))
    }

    private fun openPlayStoreListing() {
        Analytics.track(Analytics.Event.SETTING_CHANGED, mapOf("setting" to "rate_clicked"))
        val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$PLAY_PACKAGE"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_DOCUMENT)
        runCatching { activity.startActivity(market) }
            .onFailure { openUrl("https://play.google.com/store/apps/details?id=$PLAY_PACKAGE") }
    }

    private fun shareApp() {
        Analytics.track(Analytics.Event.SETTING_CHANGED, mapOf("setting" to "share_clicked"))
        val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, activity.uiText(R.string.share_app_text))
        runCatching {
            activity.startActivity(Intent.createChooser(send, activity.uiText(R.string.share_app)))
        }
    }

    private fun openUrl(url: String) {
        runCatching { activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            .onFailure { toast(R.string.link_open_failed) }
    }

    private fun toast(message: Int) = Toast.makeText(activity, activity.uiText(message), Toast.LENGTH_SHORT).show()

    private companion object {
        /** Play listing id; fixed so the debug build also opens the real store page. */
        const val PLAY_PACKAGE = "com.rayclip.app"
    }
}

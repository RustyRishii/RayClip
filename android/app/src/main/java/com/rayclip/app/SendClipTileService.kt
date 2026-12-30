package com.rayclip.app

import android.annotation.SuppressLint
import android.app.Dialog
import android.app.PendingIntent
import android.content.ClipboardManager
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log
import android.view.ContextThemeWrapper
import android.view.HapticFeedbackConstants
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.Window
import android.widget.Toast
import com.rayclip.app.databinding.DialogTileSendBinding
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.TextApplier
import com.rayclip.app.remoteui.ThemeApplier
import com.rayclip.app.remoteui.dp
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.Pairing

/**
 * Quick Settings tile: "Send to Mac".
 *
 * Tap → a small card opens right over Quick Settings, reads the clipboard,
 * sends it, and shows the result ("Sent to <Mac>", offline, or failed with
 * Retry). It closes itself on success.
 *
 * Why a dialog and not an activity: Android only lets a *focused window* read
 * the clipboard. The old approach launched an invisible activity, which had to
 * wait for the shade's collapse animation before it got focus (≈0.6 s, after
 * a ≈1 s binding delay), and taps during that window were easy to lose. A
 * dialog shown via [showDialog] is our own window on top of the shade, so it
 * gets focus right away and the shade never has to move.
 *
 * If the dialog can't read the clipboard (some OEM builds), it falls back to
 * the old trampoline ([SendClipActivity]).
 */
class SendClipTileService : TileService() {

    private val main = Handler(Looper.getMainLooper())
    private var dialog: Dialog? = null

    override fun onStartListening() {
        super.onStartListening()
        updateTile()
    }

    override fun onTileAdded() {
        super.onTileAdded()
        updateTile()
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        dialog = null
        super.onDestroy()
    }

    override fun onClick() {
        super.onClick()
        if (isLocked) {
            // The card can't show over the lock screen; unlock, then use the
            // activity path (which also reads the clipboard once focused).
            unlockAndRun { launchActivity(sendIntent()) }
            return
        }
        val pairing = PairStore.load(this)
        if (pairing == null) {
            launchActivity(Intent(this, MainActivity::class.java))
            return
        }
        if (dialog?.isShowing == true) return   // double tap while a send is on screen
        showSendDialog(pairing)
    }

    // ---------- in-place send card ----------

    private fun showSendDialog(pairing: Pairing) {
        val themed = ContextThemeWrapper(this, R.style.Theme_Rayclip_TileDialog)
        val view = DialogTileSendBinding.inflate(LayoutInflater.from(themed))
        val dialog = Dialog(themed).apply {
            requestWindowFeature(Window.FEATURE_NO_TITLE)
            setContentView(view.root)
            setCanceledOnTouchOutside(true)
            window?.setBackgroundDrawableResource(R.drawable.bg_tile_dialog)
            window?.setLayout(
                (resources.displayMetrics.widthPixels * DIALOG_WIDTH_FRACTION).toInt(),
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
        }
        this.dialog = dialog
        val theme = RemoteUi.current.theme
        TextApplier.apply(view.root)
        ThemeApplier.apply(view.root, theme)
        if (!theme.isDefault) {
            dialog.window?.setBackgroundDrawable(GradientDrawable().apply {
                setColor(theme.color("surface"))
                cornerRadius = view.root.dp(theme.cardCorner).toFloat()
            })
        }
        val peer = pairing.peerDeviceName.ifBlank { uiText(R.string.peer_mac_fallback) }
        view.tileSendTitle.text = uiText(R.string.tile_dialog_reading)
        view.tileSendClose.setOnClickListener { dialog.dismiss() }

        // Read as soon as the card has focus — that's what unlocks clipboard access.
        var started = false
        val decor = dialog.window?.decorView
        val focusListener = object : ViewTreeObserver.OnWindowFocusChangeListener {
            override fun onWindowFocusChanged(hasFocus: Boolean) {
                if (!hasFocus || started) return
                started = true
                decor?.viewTreeObserver?.removeOnWindowFocusChangeListener(this)
                readClipboardThenSend(dialog, view, pairing, peer, attempt = 0)
            }
        }
        decor?.viewTreeObserver?.addOnWindowFocusChangeListener(focusListener)
        // If focus never arrives (unexpected OEM behaviour), use the activity path.
        main.postDelayed({
            if (!started && dialog.isShowing) {
                started = true
                Log.w(TAG, "Send card never got focus; falling back to activity.")
                dialog.dismiss()
                launchActivity(sendIntent())
            }
        }, FOCUS_TIMEOUT_MS)

        showDialog(dialog)
    }

    private fun readClipboardThenSend(
        dialog: Dialog,
        view: DialogTileSendBinding,
        pairing: Pairing,
        peer: String,
        attempt: Int,
    ) {
        if (!dialog.isShowing) return
        val text = readClipboard()
        if (text.isNullOrEmpty()) {
            // Focus can reach the clipboard service a beat after the window;
            // give it a few short retries before calling it empty.
            if (attempt < READ_RETRIES) {
                main.postDelayed({ readClipboardThenSend(dialog, view, pairing, peer, attempt + 1) }, READ_RETRY_MS)
                return
            }
            showResult(view, Outcome.EMPTY, peer)
            return
        }

        ClipboardHistory.add(applicationContext, text, ClipboardHistory.SOURCE_ANDROID)
        view.tileSendPreview.text = text.trim()
        view.tileSendPreview.visibility = View.VISIBLE
        startSend(dialog, view, pairing, peer, text)
    }

    private fun startSend(
        dialog: Dialog,
        view: DialogTileSendBinding,
        pairing: Pairing,
        peer: String,
        text: String,
    ) {
        view.tileSendTitle.text = uiText(R.string.tile_dialog_sending, peer)
        view.tileSendProgress.visibility = View.VISIBLE
        view.tileSendIcon.visibility = View.GONE
        view.tileSendDetail.visibility = View.GONE
        view.tileSendActions.visibility = View.GONE
        ClipboardTextSender.send(
            applicationContext,
            text,
            pairing,
            source = SendClipActivity.SOURCE_QS_TILE,
        ) { result ->
            if (!dialog.isShowing) {
                // Card was dismissed (or torn down by the system) mid-send:
                // still tell the user how it went.
                toastResult(result)
                return@send
            }
            when (result) {
                ClipboardTextSender.Result.DELIVERED -> {
                    showResult(view, Outcome.SENT, peer)
                    main.postDelayed({ if (dialog.isShowing) dialog.dismiss() }, AUTO_CLOSE_MS)
                }
                ClipboardTextSender.Result.SAVED_OFFLINE -> showResult(view, Outcome.OFFLINE, peer)
                ClipboardTextSender.Result.FAILED -> {
                    showResult(view, Outcome.FAILED, peer)
                    view.tileSendRetry.setOnClickListener { startSend(dialog, view, pairing, peer, text) }
                }
            }
        }
    }

    private enum class Outcome { SENT, OFFLINE, FAILED, EMPTY }

    private fun toastResult(result: ClipboardTextSender.Result) {
        val msg = when (result) {
            ClipboardTextSender.Result.DELIVERED -> R.string.toast_sent
            ClipboardTextSender.Result.SAVED_OFFLINE -> R.string.toast_sent_offline
            ClipboardTextSender.Result.FAILED -> R.string.toast_send_failed
        }
        Toast.makeText(applicationContext, uiText(msg), Toast.LENGTH_SHORT).show()
    }

    private fun showResult(view: DialogTileSendBinding, outcome: Outcome, peer: String) {
        val (iconRes, color) = when (outcome) {
            Outcome.SENT -> R.drawable.ic_status_ok to "success"
            Outcome.OFFLINE -> R.drawable.ic_status_later to "warning"
            Outcome.FAILED, Outcome.EMPTY -> R.drawable.ic_status_error to "error"
        }
        view.tileSendProgress.visibility = View.GONE
        view.tileSendIcon.setImageResource(iconRes)
        view.tileSendIcon.imageTintList = ColorStateList.valueOf(RemoteUi.current.theme.color(color))
        view.tileSendIcon.visibility = View.VISIBLE
        view.tileSendTitle.text = when (outcome) {
            Outcome.SENT -> uiText(R.string.tile_dialog_sent, peer)
            Outcome.OFFLINE -> uiText(R.string.tile_dialog_offline_title)
            Outcome.FAILED -> uiText(R.string.tile_dialog_failed_title)
            Outcome.EMPTY -> uiText(R.string.toast_clipboard_empty)
        }
        val detail = when (outcome) {
            Outcome.OFFLINE -> uiText(R.string.tile_dialog_offline_body, peer)
            Outcome.FAILED -> uiText(R.string.tile_dialog_failed_body)
            Outcome.EMPTY -> uiText(R.string.tile_dialog_empty_body)
            Outcome.SENT -> null
        }
        view.tileSendDetail.text = detail
        view.tileSendDetail.visibility = if (detail != null) View.VISIBLE else View.GONE
        view.tileSendActions.visibility = if (outcome == Outcome.SENT) View.GONE else View.VISIBLE
        view.tileSendRetry.visibility = if (outcome == Outcome.FAILED) View.VISIBLE else View.GONE
        val haptic = when {
            Build.VERSION.SDK_INT < Build.VERSION_CODES.R -> HapticFeedbackConstants.CONTEXT_CLICK
            outcome == Outcome.SENT -> HapticFeedbackConstants.CONFIRM
            else -> HapticFeedbackConstants.REJECT
        }
        view.root.performHapticFeedback(haptic)
    }

    private fun readClipboard(): String? = try {
        val cm = getSystemService(ClipboardManager::class.java)
        cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(this)?.toString()
    } catch (e: Exception) {
        null
    }

    // ---------- activity fallback ----------

    private fun sendIntent(): Intent =
        if (PairStore.isPaired(this)) SendClipActivity.intent(this, SendClipActivity.SOURCE_QS_TILE)
        else Intent(this, MainActivity::class.java)

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun launchActivity(intent: Intent) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val pi = PendingIntent.getActivity(
                this,
                REQUEST_CODE,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            startActivityAndCollapse(pi)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }

    // ---------- tile appearance ----------

    private fun updateTile() {
        val tile = qsTile ?: return
        val pairing = PairStore.load(this)
        val label = uiText(R.string.tile_send_label)
        val subtitle = when {
            pairing == null -> uiText(R.string.tile_send_subtitle_unpaired)
            pairing.peerDeviceName.isNotBlank() -> pairing.peerDeviceName
            else -> uiText(R.string.tile_send_subtitle)
        }
        val description = uiText(R.string.bubble_desc)
        // SystemUI only keeps ~3 custom tiles bound and favours the ones that
        // updated *least* recently. Calling updateTile() on every QS open
        // pushed us to the back of that queue, so a tap had to wait seconds
        // for a slot. Only push an update when something actually changed.
        val unchanged = tile.state == Tile.STATE_INACTIVE &&
            tile.label?.toString() == label &&
            tile.contentDescription?.toString() == description &&
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || tile.subtitle?.toString() == subtitle)
        if (unchanged) return
        // An action tile, not a toggle: always "inactive" so it stays tappable.
        tile.state = Tile.STATE_INACTIVE
        tile.label = label
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = subtitle
        tile.contentDescription = description
        tile.updateTile()
    }

    private companion object {
        const val TAG = "RayclipTile"
        const val REQUEST_CODE = 0x7153
        const val DIALOG_WIDTH_FRACTION = 0.88f
        const val FOCUS_TIMEOUT_MS = 3_000L
        const val READ_RETRIES = 3
        const val READ_RETRY_MS = 80L
        const val AUTO_CLOSE_MS = 1_100L
    }
}

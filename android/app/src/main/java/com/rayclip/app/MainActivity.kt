package com.rayclip.app

import android.Manifest
import android.app.DownloadManager
import android.app.StatusBarManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.DialogInterface
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.DocumentsContract
import android.provider.Settings
import android.text.Editable
import android.text.TextUtils
import android.text.TextWatcher
import android.text.format.Formatter
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.LinearLayout
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.widget.doAfterTextChanged
import com.google.android.material.button.MaterialButton
import com.google.android.material.card.MaterialCardView
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.rayclip.app.api.RayClipApi
import com.rayclip.app.databinding.ActivityMainBinding
import com.rayclip.app.databinding.DialogSnoozeCustomBinding
import com.rayclip.app.databinding.DialogSnoozeDurationBinding
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.Pairing
import com.rayclip.app.settings.RayClipSettings
import com.rayclip.app.settings.ReceivedFileHistory
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : AppCompatActivity() {

    private lateinit var binding: ActivityMainBinding
    private lateinit var api: RayClipApi
    private lateinit var clipboardManager: ClipboardManager

    private enum class UiState { CHOOSE, SHOWING, ENTERING }
    private var uiState = UiState.CHOOSE

    private val pollHandler = Handler(Looper.getMainLooper())
    private var pollRunnable: Runnable? = null
    private var pendingPairing: RayClipApi.PairNew? = null
    private var lastScreenKey: String? = null
    private var pairedTab = R.id.nav_home
    private var editingDeviceName = false
    private var waitingForOverlayPermission = false
    private var overlayPermissionWatchStartedAt = 0L
    private val localClipboardListener = ClipboardManager.OnPrimaryClipChangedListener {
        captureCurrentClipboard()
    }
    private val barcodeScanner by lazy {
        val opts = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
            .enableAutoZoom()
            .build()
        GmsBarcodeScanning.getClient(this, opts)
    }

    // Room updates while the app is open → refresh pairing/name state immediately.
    private val unpairReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                ClipboardSyncService.ACTION_UNPAIRED -> {
                    stopPolling()
                    uiState = UiState.CHOOSE
                    binding.codeInput.text?.clear()
                    refreshUi()
                }
                ClipboardSyncService.ACTION_PAIRING_UPDATED -> refreshUi()
                ReceivedFileHistory.ACTION_CHANGED -> renderReceivedFileHistory()
                ClipboardHistory.ACTION_CHANGED -> renderClipboardHistory()
            }
        }
    }

    private val notifPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { refreshUi() }

    private val overlayLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { onOverlayPermissionResult() }

    // After the media-images grant returns, finalize the pending screenshot mode.
    private var pendingScreenshotMode: String? = null
    private val mediaPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        val mode = pendingScreenshotMode ?: RayClipSettings.SCREENSHOT_OFF
        pendingScreenshotMode = null
        if (granted) {
            RayClipSettings.setScreenshotMode(this, mode)
            ClipboardSyncService.start(this)
        } else {
            RayClipSettings.setScreenshotMode(this, RayClipSettings.SCREENSHOT_OFF)
            toast(getString(R.string.perm_images_needed))
        }
        refreshUi()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)
        window.statusBarColor = ContextCompat.getColor(this, R.color.rc_canvas)
        window.navigationBarColor = ContextCompat.getColor(this, R.color.rc_paper)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            var flags = window.decorView.systemUiVisibility
            flags = flags or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                flags = flags or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
            }
            window.decorView.systemUiVisibility = flags
        }
        api = RayClipApi(this)
        clipboardManager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        ViewCompat.setOnApplyWindowInsetsListener(binding.root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            val navigationBars = insets.getInsets(WindowInsetsCompat.Type.navigationBars())
            view.setPadding(bars.left, bars.top, bars.right, 0)
            // The tab bar absorbs the bottom inset only after pairing.
            val bottom = if (binding.bottomNav.visibility == View.VISIBLE) 0 else navigationBars.bottom
            binding.contentScroll.apply {
                setPadding(paddingLeft, paddingTop, paddingRight, dp(24) + bottom)
            }
            binding.bottomNav.setPadding(
                dp(BOTTOM_NAV_HORIZONTAL_PADDING_DP),
                dp(BOTTOM_NAV_TOP_PADDING_DP),
                dp(BOTTOM_NAV_HORIZONTAL_PADDING_DP),
                navigationBars.bottom + dp(BOTTOM_NAV_BASE_BOTTOM_PADDING_DP)
            )
            insets
        }
        ViewCompat.requestApplyInsets(binding.root)

        binding.deviceNameInput.setText(RayClipSettings.getDeviceName(this))
        binding.deviceNameInput.isEnabled = false
        binding.deviceNameEditButton.setOnClickListener { onDeviceNameEditSave() }
        binding.deviceNameInput.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {
                validateDeviceName(showWarning = editingDeviceName)
            }
            override fun afterTextChanged(s: Editable?) {}
        })

        binding.showCodeButton.setOnClickListener { onShowCode() }
        binding.enterCodeButton.setOnClickListener { uiState = UiState.ENTERING; refreshUi() }
        binding.scanQrButton.setOnClickListener { onScanQrToPair() }
        binding.cancelCodeButton.setOnClickListener { stopPolling(); uiState = UiState.CHOOSE; refreshUi() }
        binding.pairButton.setOnClickListener { onPair() }
        binding.scanQrPairButton.setOnClickListener { onScanQrToPair() }
        binding.backButton.setOnClickListener { uiState = UiState.CHOOSE; binding.codeInput.text?.clear(); refreshUi() }
        binding.unpairButton.setOnClickListener { onUnpair() }
        binding.whyPermissionsButton.setOnClickListener {
            startActivity(Intent(this, PermissionsActivity::class.java))
        }
        binding.getMacRow.setOnClickListener { openGetMac("settings") }
        binding.getMacRowUnpaired.setOnClickListener { openGetMac("unpaired") }
        binding.rateAppRow.setOnClickListener { openPlayStoreListing() }
        binding.shareAppRow.setOnClickListener { shareApp() }
        binding.versionText.text = getString(R.string.version_label, BuildConfig.VERSION_NAME)

        maybeShowOnboarding()

        binding.sendClipboardButton.setOnClickListener { onSendClipboardNow() }
        binding.clearClipboardButton.setOnClickListener { confirmClearClipboard() }
        binding.clipboardSearchInput.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {
                renderClipboardHistory()
            }
            override fun afterTextChanged(s: Editable?) {}
        })
        binding.bubbleSwitch.setOnClickListener { onBubbleSwitchClicked() }
        binding.showBubbleNowButton.setOnClickListener { showBubbleNow() }
        binding.snoozeDurationRow.setOnClickListener { showSnoozeDurationPicker() }
        setupQuickSendCard()
        binding.ignoreBatteryButton.setOnClickListener { requestIgnoreBattery() }
        binding.toggleSyncButton.setOnClickListener { onToggleSync() }
        binding.openDownloadsButton.setOnClickListener { openDownloadsFolder() }
        binding.deleteHistoryButton.setOnClickListener { deleteReceivedFileHistory() }
        binding.screenshotOff.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_OFF) }
        binding.screenshotOneTap.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_ONE_TAP) }
        binding.screenshotAuto.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_AUTO) }

        setupBottomNav()

        // Long-press-the-icon "Send clip" shortcut. Published here (foreground,
        // user unlocked) rather than in Application, which can run in direct boot.
        AppShortcuts.publish(this)

        if (PairStore.isPaired(this)) requestNotifPermissionIfNeeded()
    }

    override fun onResume() {
        super.onResume()
        val filter = IntentFilter().apply {
            addAction(ClipboardSyncService.ACTION_UNPAIRED)
            addAction(ClipboardSyncService.ACTION_PAIRING_UPDATED)
            addAction(ReceivedFileHistory.ACTION_CHANGED)
            addAction(ClipboardHistory.ACTION_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(unpairReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(unpairReceiver, filter)
        }
        clipboardManager.addPrimaryClipChangedListener(localClipboardListener)
        captureCurrentClipboard()
        refreshUi()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) captureCurrentClipboard()
    }

    /** Show the first-launch intro once, before the user has paired. */
    private fun maybeShowOnboarding() {
        if (!RayClipSettings.isOnboardingSeen(this) && !PairStore.isPaired(this)) {
            startActivity(Intent(this, OnboardingActivity::class.java))
        }
    }

    override fun onPause() {
        super.onPause()
        if (!editingDeviceName) persistDeviceName()
        runCatching { clipboardManager.removePrimaryClipChangedListener(localClipboardListener) }
        try { unregisterReceiver(unpairReceiver) } catch (_: Exception) {}
    }

    override fun onDestroy() {
        waitingForOverlayPermission = false
        super.onDestroy()
    }

    // ---------- pairing: show a code ----------

    private fun onShowCode() {
        persistDeviceName()
        binding.showCodeButton.isEnabled = false
        Analytics.track(
            Analytics.Event.PAIRING_STARTED,
            mapOf("method" to "show_code"),
        )
        api.pairNew(RayClipSettings.getDeviceName(this)) { result ->
            runOnUiThread {
                binding.showCodeButton.isEnabled = true
                result.fold(
                    onSuccess = { pn ->
                        pendingPairing = pn
                        uiState = UiState.SHOWING
                        binding.codeText.text = spaced(pn.code)
                        binding.qrCodeImage.setImageBitmap(
                            createPairQrBitmap(pn.qrValue.ifEmpty { "rayclip://pair?code=${pn.code}&v=1" })
                        )
                        refreshUi()
                        startPolling(pn)
                    },
                    onFailure = {
                        Analytics.track(
                            Analytics.Event.PAIRING_FAILED,
                            mapOf("method" to "show_code", "reason" to "network"),
                        )
                        toast(getString(R.string.pair_error_network))
                    }
                )
            }
        }
    }

    private fun startPolling(pn: RayClipApi.PairNew) {
        stopPolling()
        pendingPairing = pn
        val deadline = System.currentTimeMillis() + pn.expiresInSec * 1000L
        val runnable = object : Runnable {
            override fun run() {
                if (pendingPairing !== pn) return
                if (System.currentTimeMillis() > deadline) {
                    stopPolling(); uiState = UiState.CHOOSE
                    Analytics.track(
                        Analytics.Event.PAIRING_FAILED,
                        mapOf("method" to "show_code", "reason" to "expired"),
                    )
                    toast(getString(R.string.pair_error_expired)); refreshUi()
                    return
                }
                api.pairStatus(pn.code, pn.roomToken) { result ->
                    runOnUiThread {
                        if (pendingPairing !== pn) return@runOnUiThread
                        val status = result.getOrNull()
                        if (status?.status == "claimed") {
                            completePairing(pn, status.peerDeviceName.ifEmpty { "Mac" }, "show_code")
                        } else {
                            pollHandler.postDelayed(this, 2000)
                        }
                    }
                }
            }
        }
        pollRunnable = runnable
        pollHandler.postDelayed(runnable, 2000)
    }

    private fun stopPolling() {
        pollRunnable?.let { pollHandler.removeCallbacks(it) }
        pollRunnable = null
        pendingPairing = null
    }

    private fun completePairing(pn: RayClipApi.PairNew, peerName: String, method: String) {
        stopPolling()
        PairStore.save(this, Pairing(pn.roomId, pn.roomKey, pn.roomToken, peerName))
        requestNotifPermissionIfNeeded()
        RayClipSettings.setSyncEnabled(this, true)
        ClipboardSyncService.start(this)
        Analytics.track(
            Analytics.Event.PAIRING_COMPLETED,
            mapOf("method" to method, "peer_platform" to "macos"),
        )
        uiState = UiState.CHOOSE
        refreshUi()
    }

    // ---------- pairing: enter a code ----------

    private fun onPair() {
        val code = binding.codeInput.text?.toString()?.trim().orEmpty()
        if (code.length != 6) { toast(getString(R.string.pair_need_six)); return }
        pairWithCode(code, "manual_code")
    }

    private fun pairWithCode(code: String, method: String) {
        persistDeviceName()
        binding.pairButton.isEnabled = false
        binding.scanQrPairButton.isEnabled = false
        Analytics.track(
            Analytics.Event.PAIRING_STARTED,
            mapOf("method" to method),
        )
        api.pairClaim(code, RayClipSettings.getDeviceName(this)) { result ->
            runOnUiThread {
                binding.pairButton.isEnabled = true
                binding.scanQrPairButton.isEnabled = true
                result.fold(
                    onSuccess = { pc ->
                        PairStore.save(this, Pairing(pc.roomId, pc.roomKey, pc.roomToken,
                            pc.peerDeviceName.ifEmpty { "Mac" }))
                        requestNotifPermissionIfNeeded()
                        RayClipSettings.setSyncEnabled(this, true)
                        ClipboardSyncService.start(this)
                        Analytics.track(
                            Analytics.Event.PAIRING_COMPLETED,
                            mapOf("method" to method, "peer_platform" to "macos"),
                        )
                        binding.codeInput.text?.clear()
                        uiState = UiState.CHOOSE
                        refreshUi()
                    },
                    onFailure = {
                        Analytics.track(
                            Analytics.Event.PAIRING_FAILED,
                            mapOf("method" to method, "reason" to "invalid_or_network"),
                        )
                        toast(getString(R.string.pair_error_invalid))
                    }
                )
            }
        }
    }

    private fun onScanQrToPair() {
        persistDeviceName()
        binding.scanQrButton.isEnabled = false
        binding.scanQrPairButton.isEnabled = false
        barcodeScanner.startScan()
            .addOnSuccessListener { barcode ->
                val code = parsePairCodeFromQr(barcode.rawValue)
                if (code == null) {
                    Analytics.track(
                        Analytics.Event.PAIRING_FAILED,
                        mapOf("method" to "qr_scan", "reason" to "invalid_qr"),
                    )
                    toast(getString(R.string.pair_error_qr_invalid))
                    return@addOnSuccessListener
                }
                binding.codeInput.setText(code)
                if (uiState != UiState.ENTERING) uiState = UiState.ENTERING
                refreshUi()
                pairWithCode(code, "qr_scan")
            }
            .addOnFailureListener {
                Analytics.track(
                    Analytics.Event.PAIRING_FAILED,
                    mapOf("method" to "qr_scan", "reason" to "scanner_failed"),
                )
                toast(getString(R.string.pair_error_network))
            }
            .addOnCompleteListener {
                binding.scanQrButton.isEnabled = true
                binding.scanQrPairButton.isEnabled = true
            }
    }

    private fun onUnpair() {
        AlertDialog.Builder(this)
            .setTitle(R.string.unpair_confirm_title)
            .setMessage(R.string.unpair_confirm_body)
            .setNegativeButton(android.R.string.cancel, null)
            .setPositiveButton(R.string.unpair_confirm_action) { _, _ -> performUnpair() }
            .show()
    }

    private fun performUnpair() {
        // Notify the Mac (so its notch shows "Device unpaired") before tearing down.
        PairStore.load(this)?.let { api.unpair(it.roomId, it.roomToken) }
        Analytics.track(Analytics.Event.PAIRING_REMOVED)
        stopPolling()
        ClipboardSyncService.stop(this)
        PairStore.clear(this)
        uiState = UiState.CHOOSE
        pairedTab = R.id.nav_home
        refreshUi()
    }

    // ---------- paired controls ----------

    /**
     * Send whatever is on the clipboard right now. Delegates to SendClipActivity,
     * the focus-trampoline that's allowed to read the clipboard (Android 10+ only
     * lets a focused window read it), so the in-app button and the floating bubble
     * share one code path (local Wi-Fi → server fallback, toasts).
     */
    private fun onSendClipboardNow() {
        if (!PairStore.isPaired(this)) {
            toast(getString(R.string.toast_not_paired)); return
        }
        startActivity(Intent(this, SendClipActivity::class.java).apply {
            putExtra(SendClipActivity.EXTRA_SOURCE, "in_app")
        })
    }

    private fun onToggleSync() {
        val nowOn = !RayClipSettings.isSyncEnabled(this)
        RayClipSettings.setSyncEnabled(this, nowOn)
        if (nowOn) ClipboardSyncService.start(this) else ClipboardSyncService.stop(this)
        Analytics.track(
            Analytics.Event.SETTING_CHANGED,
            mapOf("setting" to "sync_enabled", "enabled" to nowOn),
        )
        refreshUi()
    }

    private fun onBubbleSwitchClicked() {
        if (binding.bubbleSwitch.isChecked) {
            if (!BubbleOverlay.canDrawOverlays(this)) {
                toast(getString(R.string.bubble_permission_opening))
                waitingForOverlayPermission = true
                overlayPermissionWatchStartedAt = System.currentTimeMillis()
                overlayLauncher.launch(
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
                )
                scheduleOverlayPermissionCheck()
                binding.bubbleSwitch.isChecked = false
                return
            }
            enableBubble()
        } else {
            RayClipSettings.setBubbleEnabled(this, false)
            ClipboardSyncService.setBubble(this, false)
            Analytics.track(
                Analytics.Event.SETTING_CHANGED,
                mapOf("setting" to "bubble_enabled", "enabled" to false),
            )
        }
        refreshUi()
    }

    private fun showBubbleNow() {
        RayClipSettings.setBubbleSnoozeUntil(this, 0L)
        ClipboardSyncService.setBubble(this, true)
        refreshUi()
    }

    private fun showSnoozeDurationPicker() {
        val presets = BubbleSnooze.OPTIONS_MINUTES
        val currentMinutes = BubbleSnooze.durationMinutes(this)
        // What Save will store. Starts as the current value (which may be a
        // typed-in custom one) and follows the slider once the user drags it.
        var selectedMinutes = currentMinutes
        val view = DialogSnoozeDurationBinding.inflate(layoutInflater)

        fun render() {
            view.snoozeValueText.text = BubbleSnooze.durationLabel(this, selectedMinutes)
            view.snoozeValueCaption.text = when {
                BubbleSnooze.isIndefinite(selectedMinutes) -> getString(R.string.snooze_caption_indefinite)
                BubbleSnooze.isCustom(selectedMinutes) -> getString(R.string.snooze_caption_custom)
                else -> getString(R.string.snooze_caption)
            }
        }

        view.snoozeSlider.valueFrom = 0f
        view.snoozeSlider.valueTo = (presets.size - 1).toFloat()
        view.snoozeSlider.value = BubbleSnooze.nearestPresetIndex(currentMinutes).toFloat()
        view.snoozeSlider.setLabelFormatter { value ->
            BubbleSnooze.durationLabel(this, presets[value.toInt().coerceIn(presets.indices)])
        }
        view.snoozeSlider.addOnChangeListener { slider, value, fromUser ->
            if (!fromUser) return@addOnChangeListener
            selectedMinutes = presets[value.toInt().coerceIn(presets.indices)]
            slider.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
            render()
        }
        view.snoozeMinLabel.text = BubbleSnooze.durationLabel(this, presets.first())
        view.snoozeMaxLabel.text = BubbleSnooze.durationLabel(this, presets.last())
        render()

        val dialog = AlertDialog.Builder(this)
            .setTitle(R.string.snooze_duration_dialog_title)
            .setView(view.root)
            .setNegativeButton(R.string.btn_cancel, null)
            .setPositiveButton(R.string.btn_save) { _, _ ->
                if (selectedMinutes != currentMinutes) {
                    saveSnoozeMinutes(selectedMinutes, custom = BubbleSnooze.isCustom(selectedMinutes))
                }
            }
            .create()
        view.snoozeCustomButton.setOnClickListener {
            dialog.dismiss()
            showCustomSnoozeInput(selectedMinutes)
        }
        dialog.show()
    }

    /** Ask for a snooze length in whole minutes ([BubbleSnooze.MIN_CUSTOM_MINUTES]..[BubbleSnooze.MAX_CUSTOM_MINUTES]). */
    private fun showCustomSnoozeInput(currentMinutes: Int) {
        val min = BubbleSnooze.MIN_CUSTOM_MINUTES
        val max = BubbleSnooze.MAX_CUSTOM_MINUTES
        val view = DialogSnoozeCustomBinding.inflate(layoutInflater)
        view.customSnoozeLayout.helperText = getString(R.string.snooze_custom_helper, min, max)
        if (!BubbleSnooze.isIndefinite(currentMinutes)) {
            // ASCII digits regardless of locale, so the number field can parse it back.
            view.customSnoozeInput.setText(String.format(Locale.ROOT, "%d", currentMinutes))
            view.customSnoozeInput.setSelection(view.customSnoozeInput.length())
        }

        val dialog = AlertDialog.Builder(this)
            .setTitle(R.string.snooze_custom_title)
            .setMessage(R.string.snooze_custom_message)
            .setView(view.root)
            .setNegativeButton(R.string.btn_cancel, null)
            // Listener is attached in onShow so invalid input doesn't close the dialog.
            .setPositiveButton(R.string.btn_save, null)
            .create()

        fun submit() {
            val minutes = view.customSnoozeInput.text?.toString()?.trim()?.toIntOrNull()
            if (minutes == null || minutes !in min..max) {
                view.customSnoozeLayout.error = getString(R.string.snooze_custom_error, min, max)
                return
            }
            dialog.dismiss()
            saveSnoozeMinutes(minutes, custom = true)
        }

        view.customSnoozeInput.doAfterTextChanged { view.customSnoozeLayout.error = null }
        view.customSnoozeInput.setOnEditorActionListener { _, actionId, _ ->
            if (actionId == EditorInfo.IME_ACTION_DONE) { submit(); true } else false
        }
        dialog.setOnShowListener {
            dialog.getButton(DialogInterface.BUTTON_POSITIVE).setOnClickListener { submit() }
            view.customSnoozeInput.requestFocus()
        }
        dialog.window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE)
        dialog.show()
    }

    private fun saveSnoozeMinutes(minutes: Int, custom: Boolean) {
        RayClipSettings.setBubbleSnoozeMinutes(this, minutes)
        Analytics.track(
            Analytics.Event.SETTING_CHANGED,
            mapOf("setting" to "bubble_snooze_minutes", "minutes" to minutes, "custom" to custom),
        )
        // refreshUi() restarts the (paired) service, which refreshes the
        // notification's "Snooze …" action label to the new duration.
        refreshUi()
    }

    private fun setupQuickSendCard() {
        val canPrompt = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        binding.addTileButton.visibility = gone(canPrompt)
        binding.quickSendManualTileText.visibility = gone(!canPrompt)
        binding.addTileButton.setOnClickListener { requestAddQuickSettingsTile() }
    }

    private fun requestAddQuickSettingsTile() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val statusBar = getSystemService(StatusBarManager::class.java) ?: run {
            toast(getString(R.string.tile_add_failed)); return
        }
        runCatching {
            statusBar.requestAddTileService(
                ComponentName(this, SendClipTileService::class.java),
                getString(R.string.tile_send_label),
                Icon.createWithResource(this, R.drawable.ic_tile_send),
                mainExecutor,
            ) { result ->
                when (result) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> {
                        Analytics.track(
                            Analytics.Event.SETTING_CHANGED,
                            mapOf("setting" to "qs_tile", "enabled" to true),
                        )
                        toast(getString(R.string.tile_added))
                    }
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED ->
                        toast(getString(R.string.tile_already_added))
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> Unit // user declined
                    else -> toast(getString(R.string.tile_add_failed))
                }
            }
        }.onFailure { toast(getString(R.string.tile_add_failed)) }
    }

    private fun onOverlayPermissionResult() {
        if (BubbleOverlay.canDrawOverlays(this)) {
            completeOverlayPermissionGrant()
        }
        refreshUi()
    }

    private fun enableBubble() {
        RayClipSettings.setBubbleEnabled(this, true)
        ClipboardSyncService.start(this)
        ClipboardSyncService.setBubble(this, true)
        Analytics.track(
            Analytics.Event.SETTING_CHANGED,
            mapOf("setting" to "bubble_enabled", "enabled" to true),
        )
    }

    private fun scheduleOverlayPermissionCheck(delayMillis: Long = 500L) {
        pollHandler.postDelayed({ checkOverlayPermissionFromSettings() }, delayMillis)
    }

    private fun checkOverlayPermissionFromSettings() {
        if (!waitingForOverlayPermission) return
        if (BubbleOverlay.canDrawOverlays(this)) {
            completeOverlayPermissionGrant()
            startActivity(
                Intent(this, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
            )
            return
        }
        val elapsed = System.currentTimeMillis() - overlayPermissionWatchStartedAt
        if (elapsed < OVERLAY_PERMISSION_WATCH_TIMEOUT_MS) {
            scheduleOverlayPermissionCheck(delayMillis = 700L)
        } else {
            waitingForOverlayPermission = false
            refreshUi()
        }
    }

    private fun completeOverlayPermissionGrant() {
        val shouldToast = waitingForOverlayPermission || !RayClipSettings.isBubbleEnabled(this)
        waitingForOverlayPermission = false
        binding.bubbleSwitch.isChecked = true
        enableBubble()
        refreshUi()
        if (shouldToast) toast(getString(R.string.bubble_enabled_toast))
    }

    private fun onScreenshotModeChosen(mode: String) {
        if (mode == RayClipSettings.SCREENSHOT_OFF) {
            RayClipSettings.setScreenshotMode(this, mode)
            ClipboardSyncService.start(this)
            Analytics.track(
                Analytics.Event.SETTING_CHANGED,
                mapOf("setting" to "screenshot_mode", "mode" to mode),
            )
            refreshUi()
            return
        }

        if (hasImagePermission()) {
            RayClipSettings.setScreenshotMode(this, mode)
            ClipboardSyncService.start(this)
            Analytics.track(
                Analytics.Event.SETTING_CHANGED,
                mapOf("setting" to "screenshot_mode", "mode" to mode),
            )
        } else {
            pendingScreenshotMode = mode
            mediaPermissionLauncher.launch(imagePermission())
        }
        refreshUi()
    }

    private fun imagePermission(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_IMAGES
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun hasImagePermission(): Boolean =
        ContextCompat.checkSelfPermission(this, imagePermission()) == PackageManager.PERMISSION_GRANTED

    // ---------- UI ----------

    private fun refreshUi() {
        val paired = PairStore.isPaired(this)
        // Animate the swap between pairing screens (staging + slow-in/out) — only
        // when the visible screen actually changes, so a plain refresh is silent.
        val screenKey = if (paired) "paired" else uiState.name
        if (screenKey != lastScreenKey) {
            lastScreenKey = screenKey
            binding.contentScroll.scrollTo(0, 0)
            android.transition.TransitionManager.beginDelayedTransition(
                binding.root as android.view.ViewGroup,
                android.transition.AutoTransition().apply { duration = 220 }
            )
        }
        binding.chooseContainer.visibility = gone(!paired && uiState == UiState.CHOOSE)
        binding.showCodeContainer.visibility = gone(!paired && uiState == UiState.SHOWING)
        binding.enterCodeContainer.visibility = gone(!paired && uiState == UiState.ENTERING)
        binding.pairedContainer.visibility = gone(paired || uiState == UiState.CHOOSE)
        if (binding.bottomNav.visibility != gone(paired)) {
            binding.bottomNav.visibility = gone(paired)
            ViewCompat.requestApplyInsets(binding.root)
        }

        if (paired) {
            val peer = PairStore.load(this)?.peerDeviceName.orEmpty()
            if (!RayClipSettings.isSyncEnabled(this)) {
                RayClipSettings.setSyncEnabled(this, true)
            }
            val syncOn = true
            binding.statusText.text = getString(R.string.paired_device, peer.ifBlank { "Mac" })
            binding.toggleSyncButton.visibility = View.GONE
            binding.bubbleSwitch.isChecked =
                RayClipSettings.isBubbleEnabled(this) && BubbleOverlay.canDrawOverlays(this)
            val mode = RayClipSettings.getScreenshotMode(this)
            val effectiveMode = if (mode != RayClipSettings.SCREENSHOT_OFF && !hasImagePermission()) {
                RayClipSettings.SCREENSHOT_OFF
            } else {
                mode
            }
            binding.screenshotModeGroup.check(
                when (effectiveMode) {
                    RayClipSettings.SCREENSHOT_ONE_TAP -> binding.screenshotOneTap.id
                    RayClipSettings.SCREENSHOT_AUTO -> binding.screenshotAuto.id
                    else -> binding.screenshotOff.id
                }
            )
            updateScreenshotModeSelection(effectiveMode)
            updateBottomNavSelection()
            refreshPairedTab()
            // Keep the receive service alive whenever paired + sync enabled.
            if (syncOn) ClipboardSyncService.start(this)
        } else {
            pairedTab = R.id.nav_home
            binding.statusText.text = getString(R.string.status_not_paired)
            binding.statusText.setTextColor(ContextCompat.getColor(this, R.color.rc_ink_2))
            updateBottomNavSelection()
            refreshPairedTab()
        }
    }

    private fun refreshPairedTab() {
        val paired = PairStore.isPaired(this)
        val showHome = pairedTab == R.id.nav_home && (paired || uiState == UiState.CHOOSE)
        binding.homeTabContainer.visibility = gone(showHome)
        binding.foldersTabContainer.visibility = gone(paired && pairedTab == R.id.nav_folders)
        binding.settingsTabContainer.visibility = gone(paired && pairedTab == R.id.nav_settings)
        binding.bubbleCard.visibility = gone(paired)
        binding.bubbleSettingsCard.visibility = gone(paired)
        binding.headerTitle.setText(
            when {
                !paired -> R.string.app_name
                pairedTab == R.id.nav_folders -> R.string.nav_folders
                pairedTab == R.id.nav_settings -> R.string.nav_settings
                else -> R.string.app_name
            }
        )
        binding.statusText.visibility = gone(paired && showHome)
        updateDeviceNameUi()
        updateBubbleSnoozedCard()
        updateSnoozeDurationRow()
        if (showHome) renderClipboardHistory()
        if (pairedTab == R.id.nav_folders) renderReceivedFileHistory()
    }

    private fun gone(visible: Boolean): Int = if (visible) View.VISIBLE else View.GONE

    private fun setupBottomNav() {
        binding.navHomeItem.setOnClickListener { selectBottomTab(R.id.nav_home) }
        binding.navFilesItem.setOnClickListener { selectBottomTab(R.id.nav_folders) }
        binding.navSettingsItem.setOnClickListener { selectBottomTab(R.id.nav_settings) }
        updateBottomNavSelection()
    }

    private fun selectBottomTab(tabId: Int) {
        if (pairedTab == tabId) return
        currentFocus?.clearFocus()
        WindowCompat.getInsetsController(window, binding.root).hide(WindowInsetsCompat.Type.ime())
        binding.contentScroll.scrollTo(0, 0)
        pairedTab = tabId
        Analytics.track(
            Analytics.Event.SETTING_CHANGED,
            mapOf("setting" to "tab", "tab" to when (tabId) {
                R.id.nav_home -> "home"
                R.id.nav_folders -> "files"
                R.id.nav_settings -> "settings"
                else -> "unknown"
            }),
        )
        updateBottomNavSelection()
        refreshPairedTab()
    }

    private fun updateBottomNavSelection() {
        val selectedIcon = ContextCompat.getColor(this, R.color.rc_on_ink)
        val unselectedIcon = ContextCompat.getColor(this, R.color.rayclip_text_dark_55)
        val textColor = ContextCompat.getColor(this, R.color.rayclip_text_dark)
        val selectedPill = ContextCompat.getDrawable(this, R.drawable.bottom_nav_selected_pill)
        val items = listOf(
            BottomNavItem(
                R.id.nav_home,
                binding.navHomeItem,
                binding.navHomePill,
                binding.navHomeIcon,
                binding.navHomeLabel
            ),
            BottomNavItem(
                R.id.nav_folders,
                binding.navFilesItem,
                binding.navFilesPill,
                binding.navFilesIcon,
                binding.navFilesLabel
            ),
            BottomNavItem(
                R.id.nav_settings,
                binding.navSettingsItem,
                binding.navSettingsPill,
                binding.navSettingsIcon,
                binding.navSettingsLabel
            ),
        )
        items.forEach { item ->
            val selected = item.tabId == pairedTab
            item.container.isSelected = selected
            item.container.isActivated = selected
            item.pill.background = if (selected) selectedPill?.constantState?.newDrawable()?.mutate() else null
            item.icon.imageTintList = ColorStateList.valueOf(if (selected) selectedIcon else unselectedIcon)
            item.label.setTextColor(textColor)
            item.label.typeface = if (selected) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        }
    }

    private data class BottomNavItem(
        val tabId: Int,
        val container: View,
        val pill: View,
        val icon: ImageView,
        val label: TextView
    )

    private fun updateScreenshotModeSelection(mode: String) {
        val selectedBg = ContextCompat.getColor(this, R.color.rayclip_brand)
        val selectedText = ContextCompat.getColor(this, R.color.rayclip_on_brand)
        val normalBg = ContextCompat.getColor(this, R.color.rc_paper)
        val normalText = ContextCompat.getColor(this, R.color.rc_ink_2)
        val pairs = listOf(
            binding.screenshotOff to RayClipSettings.SCREENSHOT_OFF,
            binding.screenshotOneTap to RayClipSettings.SCREENSHOT_ONE_TAP,
            binding.screenshotAuto to RayClipSettings.SCREENSHOT_AUTO,
        )
        pairs.forEach { (button, buttonMode) ->
            val selected = buttonMode == mode
            button.backgroundTintList = ColorStateList.valueOf(if (selected) selectedBg else normalBg)
            button.setTextColor(if (selected) selectedText else normalText)
            button.strokeWidth = if (selected) 0 else dp(1)
        }
    }

    private fun updateDeviceNameUi() {
        if (!editingDeviceName) {
            val saved = RayClipSettings.getDeviceName(this)
            if (binding.deviceNameInput.text?.toString() != saved) {
                binding.deviceNameInput.setText(saved)
            }
        }
        binding.deviceNameInput.isEnabled = editingDeviceName
        binding.deviceNameEditButton.text = getString(if (editingDeviceName) R.string.btn_save else R.string.btn_edit)
        validateDeviceName(showWarning = editingDeviceName)
    }

    private fun validateDeviceName(showWarning: Boolean): Boolean {
        val name = binding.deviceNameInput.text?.toString().orEmpty().trim()
        val valid = name.isNotEmpty() && name.length <= RayClipSettings.MAX_DEVICE_NAME_LENGTH
        binding.deviceNameLayout.error =
            if (showWarning && name.length > RayClipSettings.MAX_DEVICE_NAME_LENGTH)
                getString(R.string.device_name_limit_warning)
            else null
        binding.deviceNameEditButton.isEnabled = !editingDeviceName || valid
        return valid
    }

    private fun updateBubbleSnoozedCard() {
        val until = RayClipSettings.getBubbleSnoozeUntil(this)
        val snoozed = PairStore.isPaired(this) &&
            pairedTab == R.id.nav_home &&
            RayClipSettings.isBubbleEnabled(this) &&
            System.currentTimeMillis() < until
        binding.bubbleSnoozedCard.visibility = gone(snoozed)
        if (snoozed) {
            binding.bubbleSnoozedBody.text = if (BubbleSnooze.isIndefiniteUntil(until)) {
                getString(R.string.bubble_snoozed_body_indefinite)
            } else {
                getString(R.string.bubble_snoozed_body_until, BubbleSnooze.returnTimeLabel(this, until))
            }
        }
    }

    private fun updateSnoozeDurationRow() {
        val bubbleOn = RayClipSettings.isBubbleEnabled(this) && BubbleOverlay.canDrawOverlays(this)
        binding.snoozeDurationRow.visibility = gone(bubbleOn)
        binding.snoozeDurationValue.text =
            BubbleSnooze.durationLabel(this, BubbleSnooze.durationMinutes(this))
    }

    private fun renderClipboardHistory() {
        val query = binding.clipboardSearchInput.text?.toString()?.trim().orEmpty()
        val allEntries = ClipboardHistory.list(this)
        // Keep local clips accessible before pairing without an empty second dashboard.
        binding.homeTabContainer.visibility = gone(
            pairedTab == R.id.nav_home && (PairStore.isPaired(this) ||
                (uiState == UiState.CHOOSE && allEntries.isNotEmpty()))
        )
        binding.clearClipboardButton.visibility = gone(allEntries.isNotEmpty() && query.isBlank())
        binding.clipboardSearchLayout.visibility = gone(allEntries.isNotEmpty() || query.isNotEmpty())
        val entries = if (query.isBlank()) {
            allEntries
        } else {
            allEntries.filter { entry ->
                entry.text.contains(query, ignoreCase = true) ||
                    clipboardTime(entry.createdAtMillis).contains(query, ignoreCase = true)
            }
        }
        binding.clipboardHistoryList.removeAllViews()
        binding.clipboardHistoryEmpty.text = getString(
            if (query.isBlank()) R.string.clipboard_history_empty else R.string.clipboard_history_no_results
        )
        binding.clipboardHistoryEmpty.visibility = gone(entries.isEmpty())
        if (entries.isEmpty()) return

        entries.forEachIndexed { index, entry ->
            binding.clipboardHistoryList.addView(clipboardHistoryRow(entry), LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply {
                if (index > 0) topMargin = dp(10)
            })
        }
    }

    private fun clipboardHistoryRow(entry: ClipboardHistory.Entry): View {
        val card = MaterialCardView(this).apply {
            radius = dp(20).toFloat()
            cardElevation = 0f
            strokeWidth = 0
            setCardBackgroundColor(ContextCompat.getColor(this@MainActivity, R.color.rc_paper))
            isClickable = true
            isFocusable = true
            setOnClickListener { copyClipboardEntry(entry) }
        }
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(14), dp(6), dp(14))
        }
        val fromMac = entry.source == ClipboardHistory.SOURCE_MAC
        row.addView(ImageView(this).apply {
            setImageResource(if (fromMac) R.drawable.ic_lc_laptop else R.drawable.ic_lc_phone)
            setBackgroundResource(R.drawable.bg_icon_tile)
            setPadding(dp(9), dp(9), dp(9), dp(9))
        }, LinearLayout.LayoutParams(dp(38), dp(38)).apply { marginEnd = dp(12) })
        val textColumn = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        textColumn.addView(TextView(this).apply {
            text = entry.text
            maxLines = 4
            ellipsize = TextUtils.TruncateAt.END
            textSize = 16f
            setLineSpacing(dp(2).toFloat(), 1f)
            setTextColor(ContextCompat.getColor(this@MainActivity, R.color.rc_ink))
        })
        textColumn.addView(TextView(this).apply {
            text = getString(
                if (fromMac) R.string.clip_from_mac else R.string.clip_from_phone,
                clipboardTime(entry.createdAtMillis)
            )
            setPadding(0, dp(8), 0, 0)
            textSize = 12f
            setTextColor(ContextCompat.getColor(this@MainActivity, R.color.rc_ink_3))
        })
        row.addView(textColumn, LinearLayout.LayoutParams(
            0,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            1f,
        ))
        row.addView(clipboardDeleteButton(entry), LinearLayout.LayoutParams(dp(48), dp(48)).apply {
            marginStart = dp(4)
        })
        card.addView(row, ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
        ))
        return card
    }

    private fun clipboardDeleteButton(entry: ClipboardHistory.Entry): View =
        ImageView(this).apply {
            setImageResource(R.drawable.ic_lc_trash)
            imageTintList = ColorStateList.valueOf(ContextCompat.getColor(this@MainActivity, R.color.rc_ink_3))
            scaleType = ImageView.ScaleType.CENTER_INSIDE
            setPadding(dp(12), dp(12), dp(12), dp(12))
            val attrs = obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackgroundBorderless))
            background = attrs.getDrawable(0)
            attrs.recycle()
            contentDescription = getString(R.string.clipboard_history_delete)
            setOnClickListener { ClipboardHistory.delete(this@MainActivity, entry.id) }
        }

    private fun copyClipboardEntry(entry: ClipboardHistory.Entry) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        clipboard.setPrimaryClip(ClipData.newPlainText("Rayclip", entry.text))
        toast(getString(R.string.clipboard_history_copied))
    }

    private fun confirmClearClipboard() {
        AlertDialog.Builder(this)
            .setTitle(R.string.clear_clipboard_title)
            .setMessage(R.string.clear_clipboard_body)
            .setNegativeButton(R.string.btn_cancel, null)
            .setPositiveButton(R.string.clear_clipboard_confirm) { _, _ -> clearClipboard() }
            .show()
    }

    private fun clearClipboard() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            clipboardManager.clearPrimaryClip()
        } else {
            clipboardManager.setPrimaryClip(ClipData.newPlainText("Rayclip", ""))
        }
        ClipboardHistory.clear(this)
        binding.clipboardHistoryList.removeAllViews()
        binding.clipboardHistoryEmpty.visibility = View.VISIBLE
        toast(getString(R.string.clear_clipboard_done))
    }

    private fun captureCurrentClipboard() {
        val text = readCurrentClipboardText() ?: return
        ClipboardHistory.add(this, text, ClipboardHistory.SOURCE_ANDROID)
    }

    private fun readCurrentClipboardText(): String? = runCatching {
        if (!clipboardManager.hasPrimaryClip()) return@runCatching null
        clipboardManager.primaryClip
            ?.getItemAt(0)
            ?.coerceToText(this)
            ?.toString()
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
    }.getOrNull()

    private fun clipboardTime(timeMillis: Long): String =
        SimpleDateFormat("MMM d, yyyy, h:mm a", Locale.getDefault()).format(Date(timeMillis))

    private fun renderReceivedFileHistory() {
        val entries = ReceivedFileHistory.list(this)
        binding.historyList.removeAllViews()
        binding.emptyHistoryText.visibility = gone(entries.isEmpty())
        binding.deleteHistoryButton.visibility = gone(entries.isNotEmpty())
        entries.forEach { entry ->
            binding.historyList.addView(historyRow(entry))
        }
    }

    private fun historyRow(entry: ReceivedFileHistory.Entry): View {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(72)
            setPadding(dp(16), dp(10), dp(16), dp(10))
            isClickable = true
            isFocusable = true
            val attrs = obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackground))
            background = attrs.getDrawable(0)
            attrs.recycle()
            setOnClickListener { openHistoryEntry(entry) }
        }

        val badge = TextView(this).apply {
            gravity = Gravity.CENTER
            text = fileBadge(entry.name, entry.mimeType)
            textSize = 11f
            letterSpacing = 0.04f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(ContextCompat.getColor(this@MainActivity, R.color.rc_on_ink))
            background = roundedRect(
                fill = ContextCompat.getColor(this@MainActivity, R.color.rc_ink),
                radiusDp = 12,
            )
        }
        row.addView(badge, LinearLayout.LayoutParams(dp(44), dp(44)))

        val textColumn = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(14), 0, dp(8), 0)
        }
        row.addView(textColumn, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))

        textColumn.addView(TextView(this).apply {
            text = entry.name
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.MIDDLE
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(ContextCompat.getColor(this@MainActivity, R.color.rc_ink))
        })
        textColumn.addView(TextView(this).apply {
            text = historySubtitle(entry)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            textSize = 13f
            setPadding(0, dp(2), 0, 0)
            setTextColor(ContextCompat.getColor(this@MainActivity, R.color.rc_ink_3))
        })

        row.addView(ImageView(this).apply {
            setImageResource(R.drawable.ic_lc_chevron_right)
            imageTintList = ColorStateList.valueOf(ContextCompat.getColor(this@MainActivity, R.color.rc_ink_3))
        }, LinearLayout.LayoutParams(dp(20), dp(20)))

        return row
    }

    private fun historySubtitle(entry: ReceivedFileHistory.Entry): String {
        val receivedAt = Date(entry.receivedAtMillis)
        val date = SimpleDateFormat("dd/MM/yy", Locale.getDefault()).format(receivedAt)
        val time = SimpleDateFormat("HH:mm", Locale.getDefault()).format(receivedAt)
        val size = if (entry.sizeBytes > 0) {
            Formatter.formatShortFileSize(this, entry.sizeBytes)
        } else {
            getString(R.string.files_history_unknown_size)
        }
        return "$date · $time · $size"
    }

    private fun fileBadge(name: String, mimeType: String): String {
        val ext = name.substringAfterLast('.', "").take(4)
        if (ext.isNotBlank()) return ext.uppercase()
        return when {
            mimeType.startsWith("image/") -> "IMG"
            mimeType.startsWith("video/") -> "VID"
            mimeType.startsWith("audio/") -> "AUD"
            mimeType.contains("pdf") -> "PDF"
            else -> "FILE"
        }
    }

    private fun openHistoryEntry(entry: ReceivedFileHistory.Entry) {
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(ReceivedFileHistory.uriOf(entry), entry.mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        runCatching { startActivity(intent) }
            .onFailure { toast(getString(R.string.files_open_failed)) }
    }

    private fun openDownloadsFolder() {
        val downloadsUri = DocumentsContract.buildDocumentUri(
            "com.android.externalstorage.documents",
            "primary:Download"
        )
        val folderIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(downloadsUri, DocumentsContract.Document.MIME_TYPE_DIR)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        runCatching { startActivity(folderIntent) }
            .recoverCatching { startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)) }
            .onFailure { toast(getString(R.string.files_open_failed)) }
    }

    private fun deleteReceivedFileHistory() {
        ReceivedFileHistory.clear(this)
        renderReceivedFileHistory()
        toast(getString(R.string.files_history_cleared))
    }

    private fun roundedRect(fill: Int, radiusDp: Int): GradientDrawable =
        GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(radiusDp).toFloat()
        }

    private fun onDeviceNameEditSave() {
        if (!editingDeviceName) {
            editingDeviceName = true
            updateDeviceNameUi()
            binding.deviceNameInput.requestFocus()
            return
        }
        if (!validateDeviceName(showWarning = true)) return
        saveDeviceNameNow()
        editingDeviceName = false
        updateDeviceNameUi()
    }

    private fun persistDeviceName() {
        if (editingDeviceName) return
        saveDeviceNameNow()
    }

    private fun saveDeviceNameNow() {
        val name = binding.deviceNameInput.text?.toString().orEmpty().trim()
        if (name.isEmpty() || name.length > RayClipSettings.MAX_DEVICE_NAME_LENGTH) return
        RayClipSettings.setDeviceName(this, name)
        PairStore.load(this)?.let { pairing ->
            api.postDeviceName(
                roomId = pairing.roomId,
                roomToken = pairing.roomToken,
                sourceDeviceId = RayClipSettings.getDeviceId(this),
                sourceDeviceName = RayClipSettings.getDeviceName(this),
            )
        }
    }

    private fun parsePairCodeFromQr(raw: String?): String? {
        val text = raw?.trim().orEmpty()
        if (text.length == 6 && text.all(Char::isDigit)) return text
        val uri = runCatching { Uri.parse(text) }.getOrNull() ?: return null
        val code = uri.getQueryParameter("code")?.trim().orEmpty()
        if (code.length != 6 || !code.all(Char::isDigit)) return null
        val scheme = uri.scheme?.lowercase().orEmpty()
        val host = uri.host?.lowercase().orEmpty()
        return if (scheme == "rayclip" || host == "rayclip" || host == "pair") code else null
    }

    private fun createPairQrBitmap(value: String): Bitmap? = runCatching {
        val matrix = QRCodeWriter().encode(value, BarcodeFormat.QR_CODE, 860, 860)
        val size = matrix.width
        val pixels = IntArray(size * size)
        // QR is always black-on-white so it stays scannable regardless of theme
        // (the brand color inverts to white in dark mode).
        val on = Color.BLACK
        val off = Color.WHITE
        for (y in 0 until size) {
            val row = y * size
            for (x in 0 until size) {
                pixels[row + x] = if (matrix.get(x, y)) on else off
            }
        }
        Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).apply {
            setPixels(pixels, 0, size, 0, 0, size, size)
        }
    }.getOrNull()

    private fun spaced(code: String): String =
        if (code.length == 6) "${code.substring(0, 3)} ${code.substring(3)}" else code

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()

    private fun openGetMac(from: String) {
        Analytics.track(Analytics.Event.SETTING_CHANGED, mapOf("setting" to "get_mac_clicked", "from" to from))
        openUrl(getString(R.string.get_mac_url))
    }

    private fun openPlayStoreListing() {
        Analytics.track(Analytics.Event.SETTING_CHANGED, mapOf("setting" to "rate_clicked"))
        val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$PLAY_PACKAGE"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_DOCUMENT)
        runCatching { startActivity(market) }
            .onFailure { openUrl("https://play.google.com/store/apps/details?id=$PLAY_PACKAGE") }
    }

    private fun shareApp() {
        Analytics.track(Analytics.Event.SETTING_CHANGED, mapOf("setting" to "share_clicked"))
        val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, getString(R.string.share_app_text))
        runCatching { startActivity(Intent.createChooser(send, getString(R.string.share_app))) }
    }

    private fun openUrl(url: String) {
        runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            .onFailure { toast(getString(R.string.link_open_failed)) }
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    @Suppress("BatteryLife")
    private fun requestIgnoreBattery() {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) {
            toast("Already exempt"); return
        }
        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = Uri.parse("package:$packageName")
        }
        try { startActivity(intent) } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    private fun requestNotifPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = ContextCompat.checkSelfPermission(
            this, Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) notifPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    companion object {
        /** Play listing id; fixed so the debug build also opens the real store page. */
        private const val PLAY_PACKAGE = "com.rayclip.app"
        private const val OVERLAY_PERMISSION_WATCH_TIMEOUT_MS = 90_000L
        private const val BOTTOM_NAV_HORIZONTAL_PADDING_DP = 28
        private const val BOTTOM_NAV_TOP_PADDING_DP = 8
        private const val BOTTOM_NAV_BASE_BOTTOM_PADDING_DP = 8
    }
}

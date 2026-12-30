package com.rayclip.app

import android.Manifest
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
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.Editable
import android.text.TextWatcher
import android.text.format.Formatter
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.EditText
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
import androidx.recyclerview.widget.RecyclerView
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.rayclip.app.api.RayClipApi
import com.rayclip.app.databinding.ActivityMainBinding
import com.rayclip.app.databinding.DialogSnoozeCustomBinding
import com.rayclip.app.databinding.DialogSnoozeDurationBinding
import com.rayclip.app.databinding.ItemClipBinding
import com.rayclip.app.databinding.ItemFileBinding
import com.rayclip.app.remoteui.NativeBlock
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.RowKind
import com.rayclip.app.remoteui.RowPosition
import com.rayclip.app.remoteui.ScreenAdapter
import com.rayclip.app.remoteui.TextApplier
import com.rayclip.app.remoteui.ThemeApplier
import com.rayclip.app.remoteui.UiAction
import com.rayclip.app.remoteui.UiActions
import com.rayclip.app.remoteui.UiAssets
import com.rayclip.app.remoteui.UiConfig
import com.rayclip.app.remoteui.UiHeader
import com.rayclip.app.remoteui.UiMemory
import com.rayclip.app.remoteui.UiSchema
import com.rayclip.app.remoteui.UiTheme
import com.rayclip.app.remoteui.applyRemoteStyle
import com.rayclip.app.remoteui.showScreen
import com.rayclip.app.remoteui.tintSystemBars
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.Pairing
import com.rayclip.app.settings.RayClipSettings
import com.rayclip.app.settings.ReceivedFileHistory
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : AppCompatActivity() {

    private lateinit var binding: ActivityMainBinding
    private lateinit var api: RayClipApi
    private lateinit var clipboardManager: ClipboardManager
    private lateinit var actions: UiActions
    private lateinit var adapters: Map<String, ScreenAdapter>
    private lateinit var lists: Map<String, RecyclerView>
    private lateinit var clipsBlock: NativeBlock
    private lateinit var filesBlock: NativeBlock
    private var renderedUi: UiConfig? = null
    private var pendingFeature: UiAction? = null
    private val onMemoryChanged: () -> Unit = { adapters.values.forEach { it.onMemoryChanged() } }
    private var shownScreen: String? = null
    private var theme = UiTheme.DEFAULT
    private var bottomInset = 0
    private val onUiPublished: () -> Unit = { refreshUi() }

    // History is read off the main thread; null until the first read finishes.
    private val historyLoader = Executors.newSingleThreadExecutor()
    private var clips: List<ClipboardHistory.Entry>? = null
    private val clipTimeFormat = SimpleDateFormat("MMM d, yyyy, h:mm a", Locale.getDefault())
    private val fileTimeFormat = SimpleDateFormat("dd/MM/yy · HH:mm", Locale.getDefault())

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
                ReceivedFileHistory.ACTION_CHANGED -> loadFiles()
                ClipboardHistory.ACTION_CHANGED -> loadClips()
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
            toast(uiText(R.string.perm_images_needed))
        }
        refreshUi()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)
        api = RayClipApi(this)
        clipboardManager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        setupRemoteUi()
        UiMemory.addListener(onMemoryChanged)
        ViewCompat.setOnApplyWindowInsetsListener(binding.root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            val navigationBars = insets.getInsets(WindowInsetsCompat.Type.navigationBars())
            view.setPadding(bars.left, bars.top, bars.right, 0)
            // The tab bar absorbs the bottom inset only after pairing.
            bottomInset = if (binding.bottomNav.visibility == View.VISIBLE) 0 else navigationBars.bottom
            applyListPadding()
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

        maybeShowOnboarding()

        binding.sendClipboardButton.setOnClickListener { actions.sendClipboard() }
        binding.clearClipboardButton.setOnClickListener { confirmClearClipboard() }
        binding.clipboardSearchInput.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {
                showClips()
            }
            override fun afterTextChanged(s: Editable?) {}
        })
        binding.bubbleSwitch.setOnClickListener { onBubbleSwitchClicked() }
        binding.showBubbleNowButton.setOnClickListener { showBubbleNow() }
        binding.snoozeDurationRow.setOnClickListener { showSnoozeDurationPicker() }
        setupQuickSendCard()
        binding.deleteHistoryButton.setOnClickListener { deleteReceivedFileHistory() }
        binding.screenshotOff.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_OFF) }
        binding.screenshotOneTap.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_ONE_TAP) }
        binding.screenshotAuto.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_AUTO) }

        setupBottomNav()

        if (PairStore.isPaired(this)) requestNotifPermissionIfNeeded()
        openRequested(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openRequested(intent)
    }

    override fun onStart() {
        super.onStart()
        RemoteUi.start(onUiPublished)
    }

    override fun onStop() {
        RemoteUi.stop(onUiPublished)
        super.onStop()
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
        pendingFeature?.let(::runFeature)
        pendingFeature = null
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
        historyLoader.shutdown()
        UiMemory.removeListener(onMemoryChanged)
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
                        toast(uiText(R.string.pair_error_network))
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
                    toast(uiText(R.string.pair_error_expired)); refreshUi()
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
        if (code.length != 6) { toast(uiText(R.string.pair_need_six)); return }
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
                        toast(uiText(R.string.pair_error_invalid))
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
                    toast(uiText(R.string.pair_error_qr_invalid))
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
                toast(uiText(R.string.pair_error_network))
            }
            .addOnCompleteListener {
                binding.scanQrButton.isEnabled = true
                binding.scanQrPairButton.isEnabled = true
            }
    }

    private fun onUnpair() {
        AlertDialog.Builder(this)
            .setTitle(uiText(R.string.unpair_confirm_title))
            .setMessage(uiText(R.string.unpair_confirm_body))
            .setNegativeButton(uiText(R.string.btn_cancel), null)
            .setPositiveButton(uiText(R.string.unpair_confirm_action)) { _, _ -> performUnpair() }
            .show()
            .applyRemoteStyle()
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

    private fun onBubbleSwitchClicked() {
        if (binding.bubbleSwitch.isChecked) {
            if (!BubbleOverlay.canDrawOverlays(this)) {
                toast(uiText(R.string.bubble_permission_opening))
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
                BubbleSnooze.isIndefinite(selectedMinutes) -> uiText(R.string.snooze_caption_indefinite)
                BubbleSnooze.isCustom(selectedMinutes) -> uiText(R.string.snooze_caption_custom)
                else -> uiText(R.string.snooze_caption)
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
            .setTitle(uiText(R.string.snooze_duration_dialog_title))
            .setView(view.root)
            .setNegativeButton(uiText(R.string.btn_cancel), null)
            .setPositiveButton(uiText(R.string.btn_save)) { _, _ ->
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
        dialog.applyRemoteStyle()
    }

    /** Ask for a snooze length in whole minutes ([BubbleSnooze.MIN_CUSTOM_MINUTES]..[BubbleSnooze.MAX_CUSTOM_MINUTES]). */
    private fun showCustomSnoozeInput(currentMinutes: Int) {
        val min = BubbleSnooze.MIN_CUSTOM_MINUTES
        val max = BubbleSnooze.MAX_CUSTOM_MINUTES
        val view = DialogSnoozeCustomBinding.inflate(layoutInflater)
        view.customSnoozeLayout.helperText = uiText(R.string.snooze_custom_helper, min, max)
        if (!BubbleSnooze.isIndefinite(currentMinutes)) {
            // ASCII digits regardless of locale, so the number field can parse it back.
            view.customSnoozeInput.setText(String.format(Locale.ROOT, "%d", currentMinutes))
            view.customSnoozeInput.setSelection(view.customSnoozeInput.length())
        }

        val dialog = AlertDialog.Builder(this)
            .setTitle(uiText(R.string.snooze_custom_title))
            .setMessage(uiText(R.string.snooze_custom_message))
            .setView(view.root)
            .setNegativeButton(uiText(R.string.btn_cancel), null)
            // Listener is attached in onShow so invalid input doesn't close the dialog.
            .setPositiveButton(uiText(R.string.btn_save), null)
            .create()

        fun submit() {
            val minutes = view.customSnoozeInput.text?.toString()?.trim()?.toIntOrNull()
            if (minutes == null || minutes !in min..max) {
                view.customSnoozeLayout.error = uiText(R.string.snooze_custom_error, min, max)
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
        dialog.applyRemoteStyle()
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
            toast(uiText(R.string.tile_add_failed)); return
        }
        runCatching {
            statusBar.requestAddTileService(
                ComponentName(this, SendClipTileService::class.java),
                uiText(R.string.tile_send_label),
                Icon.createWithResource(this, R.drawable.ic_tile_send),
                mainExecutor,
            ) { result ->
                when (result) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> {
                        Analytics.track(
                            Analytics.Event.SETTING_CHANGED,
                            mapOf("setting" to "qs_tile", "enabled" to true),
                        )
                        toast(uiText(R.string.tile_added))
                    }
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED ->
                        toast(uiText(R.string.tile_already_added))
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> Unit // user declined
                    else -> toast(uiText(R.string.tile_add_failed))
                }
            }
        }.onFailure { toast(uiText(R.string.tile_add_failed)) }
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
        if (shouldToast) toast(uiText(R.string.bubble_enabled_toast))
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

    // ---------- remote UI ----------

    private fun setupRemoteUi() {
        actions = UiActions(
            this,
            source = "main",
            openTab = { selectBottomTab(tabId(it)) },
            runFeature = ::runFeature,
        )
        clipsBlock = NativeBlock(
            binding.clipboardHistoryBlock,
            mapOf("title" to binding.clipboardHistoryTitle),
            icons = mapOf("empty" to binding.clipboardHistoryEmpty),
        )
        filesBlock = NativeBlock(
            binding.fileHistoryBlock,
            mapOf(
                "title" to binding.fileHistoryTitle,
                "button" to binding.deleteHistoryButton,
                "empty" to binding.emptyHistoryText,
            ),
            icons = mapOf("empty" to binding.emptyHistoryText),
        )
        val blocks = mapOf(
            UiSchema.HOME to mapOf(
                "send_card" to NativeBlock(
                    binding.bubbleCard, mapOf("button" to binding.sendClipboardButton),
                    icons = mapOf("art" to binding.sendArt, "button" to binding.sendClipboardButton),
                    parts = mapOf("art" to binding.sendArt),
                ),
                "bubble_card" to NativeBlock(
                    binding.bubbleSettingsCard,
                    mapOf("title" to binding.bubbleTitle, "body" to binding.bubbleBody),
                    icons = mapOf("icon" to binding.bubbleIcon),
                    parts = mapOf("icon" to binding.bubbleIcon, "body" to binding.bubbleBody),
                ),
                "bubble_snoozed" to NativeBlock(
                    binding.bubbleSnoozedCard,
                    mapOf("title" to binding.bubbleSnoozedTitle, "button" to binding.showBubbleNowButton),
                    icons = mapOf("icon" to binding.bubbleSnoozedIcon),
                    parts = mapOf("icon" to binding.bubbleSnoozedIcon),
                ),
                "clipboard_history" to clipsBlock,
            ),
            UiSchema.FILES to mapOf(
                "file_history" to filesBlock,
            ),
            UiSchema.SETTINGS to mapOf(
                "screenshots_card" to NativeBlock(
                    binding.screenshotsCard, mapOf("body" to binding.screenshotsBody),
                    icons = mapOf("icon" to binding.screenshotsIcon),
                    parts = mapOf("icon" to binding.screenshotsIcon, "body" to binding.screenshotsBody),
                ),
                "quick_send_card" to NativeBlock(
                    binding.quickSendCard,
                    mapOf("body" to binding.quickSendBody, "button" to binding.addTileButton),
                    icons = mapOf("icon" to binding.quickSendIcon, "button" to binding.addTileButton),
                    parts = mapOf("icon" to binding.quickSendIcon, "body" to binding.quickSendBody),
                ),
                "device_name_card" to NativeBlock(binding.deviceNameCard),
                "unpair" to NativeBlock(
                    binding.unpairCard, mapOf("title" to binding.unpairTitle),
                    icons = mapOf("icon" to binding.unpairIcon),
                    parts = mapOf("icon" to binding.unpairIcon),
                ),
                "version" to NativeBlock(binding.versionText),
            ),
            UiSchema.PAIRING to mapOf(
                "pair_card" to NativeBlock(
                    binding.pairCard,
                    mapOf(
                        "title" to binding.pairTitle,
                        "body" to binding.pairBody,
                        "scan_button" to binding.scanQrButton,
                        "code_button" to binding.enterCodeButton,
                    ),
                    icons = mapOf(
                        "art" to binding.pairArt,
                        "scan_button" to binding.scanQrButton,
                        "code_button" to binding.enterCodeButton,
                    ),
                    parts = mapOf("art" to binding.pairArt, "body" to binding.pairBody),
                ),
                "clipboard_history" to clipsBlock,
            ),
            UiSchema.PAIRING_CODE to mapOf(
                "code_card" to NativeBlock(
                    binding.codeCard,
                    mapOf(
                        "title" to binding.codeTitle,
                        "body" to binding.codeBody,
                        "pair_button" to binding.pairButton,
                        "scan_button" to binding.scanQrPairButton,
                        "back_button" to binding.backButton,
                    ),
                    icons = mapOf("icon" to binding.codeIcon, "scan_button" to binding.scanQrPairButton),
                    parts = mapOf(
                        "icon" to binding.codeIcon,
                        "body" to binding.codeBody,
                        "scan_button" to binding.scanQrPairButton,
                    ),
                ),
            ),
        )
        adapters = blocks.mapValues { ScreenAdapter(it.value, actions::run) }
        lists = mapOf(
            UiSchema.HOME to binding.homeList,
            UiSchema.FILES to binding.filesList,
            UiSchema.SETTINGS to binding.settingsList,
            UiSchema.PAIRING to binding.pairingList,
            UiSchema.PAIRING_CODE to binding.pairingCodeList,
        )
        lists.forEach { (name, list) -> list.showScreen(adapters.getValue(name)) }
    }

    private fun renderRemoteUi() {
        val config = RemoteUi.current
        if (config === renderedUi) return
        // Re-attaching views drops focus, so wait until the user has finished typing.
        if (renderedUi != null && currentFocus is EditText) return
        renderedUi = config
        shownScreen = null
        theme = config.theme
        applyTheme()
        TextApplier.apply(binding.root)
        binding.versionText.text = uiText(R.string.version_label, BuildConfig.VERSION_NAME)
        // Long-press-the-icon "Send clip" shortcut. Published here (foreground, user unlocked)
        // rather than in Application, which can run in direct boot.
        AppShortcuts.publish(this)
        UiMemory.refreshApp()
        adapters.forEach { (name, adapter) -> adapter.render(RemoteUi.screen(name), theme) }
        listOf(
            Triple(UiSchema.HOME, binding.navHomeIcon, binding.navHomeLabel),
            Triple(UiSchema.FILES, binding.navFilesIcon, binding.navFilesLabel),
            Triple(UiSchema.SETTINGS, binding.navSettingsIcon, binding.navSettingsLabel),
        ).forEach { (name, icon, label) ->
            val tab = RemoteUi.tab(name)
            label.text = tab.label
            UiAssets.ICONS[tab.icon]?.let(icon::setImageResource)
        }
        val filesHidden = RemoteUi.tab(UiSchema.FILES).hidden
        binding.navFilesItem.visibility = gone(!filesHidden)
        if (filesHidden && pairedTab == R.id.nav_folders) pairedTab = R.id.nav_home
        updateBottomNavSelection()
        updateScreenshotModeSelection(effectiveScreenshotMode())
    }

    private fun applyTheme() {
        tintSystemBars(theme, navigationBar = "surface")
        binding.root.setBackgroundColor(theme.color("background"))
        ThemeApplier.apply(binding.topHeader, theme)
        ThemeApplier.apply(binding.showCodeContainer, theme)
        applyHeader(RemoteUi.current.header)
        binding.bottomNav.background = LayerDrawable(
            arrayOf(ColorDrawable(theme.color("line")), ColorDrawable(theme.color("surface")))
        ).apply { setLayerInset(1, 0, dp(1), 0, 0) }
        applyListPadding()
    }

    private fun applyHeader(header: UiHeader) {
        binding.headerLogo.visibility = gone(header.logo)
        binding.headerLogo.setImageResource(UiAssets.ICONS[header.icon] ?: R.drawable.ic_stat_rayclip)
        binding.headerLogo.imageTintList = header.iconColor?.let { ColorStateList.valueOf(theme.resolve(it)) }
            ?: header.icon?.let { ColorStateList.valueOf(theme.color("onPrimary")) }
        binding.headerLogo.backgroundTintList =
            header.background?.let { ColorStateList.valueOf(theme.resolve(it)) }
    }

    private fun applyListPadding() {
        val side = dp(theme.side)
        val bottom = dp(24) + bottomInset
        lists.values.forEach { it.setPadding(side, 0, side, bottom) }
        binding.contentScroll.setPadding(side, 0, side, bottom)
    }

    private fun tabId(name: String): Int = when (name) {
        UiSchema.FILES -> R.id.nav_folders
        UiSchema.SETTINGS -> R.id.nav_settings
        else -> R.id.nav_home
    }

    /** Opened from another screen with a tab to show or something to do. */
    private fun openRequested(intent: Intent) {
        intent.getStringExtra(EXTRA_TAB)?.let { selectBottomTab(tabId(it)) }
        intent.getStringExtra(EXTRA_FEATURE)?.let { name ->
            pendingFeature = UiAction.entries.firstOrNull { it.name == name }
        }
        intent.removeExtra(EXTRA_TAB)
        intent.removeExtra(EXTRA_FEATURE)
    }

    /** JSON actions that need this screen's permissions, dialogs or pairing state. */
    private fun runFeature(action: UiAction) {
        val paired = PairStore.isPaired(this)
        when (action) {
            UiAction.SCAN_QR -> if (!paired) onScanQrToPair()
            UiAction.ENTER_CODE -> if (!paired) { uiState = UiState.ENTERING; refreshUi() }
            UiAction.CLEAR_CLIPS -> confirmClearClipboard()
            UiAction.CLEAR_FILES -> deleteReceivedFileHistory()
            UiAction.ADD_TILE -> requestAddQuickSettingsTile()
            else -> if (!paired) toast(uiText(R.string.toast_not_paired)) else when (action) {
                UiAction.TOGGLE_BUBBLE -> {
                    binding.bubbleSwitch.isChecked = !binding.bubbleSwitch.isChecked
                    onBubbleSwitchClicked()
                }
                UiAction.SHOW_BUBBLE -> showBubbleNow()
                UiAction.CHOOSE_SNOOZE -> showSnoozeDurationPicker()
                UiAction.UNPAIR -> onUnpair()
                else -> Unit
            }
        }
    }

    // ---------- UI ----------

    private fun refreshUi() {
        val paired = PairStore.isPaired(this)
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
            binding.statusText.text = uiText(R.string.paired_device, peer.ifBlank { "Mac" })
            binding.bubbleSwitch.isChecked =
                RayClipSettings.isBubbleEnabled(this) && BubbleOverlay.canDrawOverlays(this)
            val effectiveMode = effectiveScreenshotMode()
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
            binding.statusText.text = uiText(R.string.status_not_paired)
            updateBottomNavSelection()
            refreshPairedTab()
        }
    }

    private fun effectiveScreenshotMode(): String {
        val mode = RayClipSettings.getScreenshotMode(this)
        return if (hasImagePermission()) mode else RayClipSettings.SCREENSHOT_OFF
    }

    private fun refreshPairedTab() {
        val paired = PairStore.isPaired(this)
        renderRemoteUi()
        if (UiMemory.refreshApp()) onMemoryChanged()
        val screen = when {
            paired && pairedTab == R.id.nav_folders -> UiSchema.FILES
            paired && pairedTab == R.id.nav_settings -> UiSchema.SETTINGS
            paired -> UiSchema.HOME
            uiState == UiState.ENTERING -> UiSchema.PAIRING_CODE
            uiState == UiState.SHOWING -> SCREEN_SHOW_CODE
            else -> UiSchema.PAIRING
        }
        showScreen(screen, fade = (if (paired) "paired" else uiState.name))
        binding.headerTitle.text = when (screen) {
            UiSchema.FILES, UiSchema.SETTINGS -> RemoteUi.tab(screen).label
            else -> RemoteUi.current.header.title ?: uiText(R.string.app_name)
        }
        binding.statusText.visibility = gone(screen == UiSchema.HOME)
        updateDeviceNameUi()
        updateBubbleSnoozedCard()
        updateSnoozeDurationRow()
        if (screen == UiSchema.HOME || screen == UiSchema.PAIRING) loadClips()
        if (screen == UiSchema.FILES) loadFiles()
    }

    /** Fades between pairing states; switching tabs is instant. */
    private fun showScreen(screen: String, fade: String) {
        if (screen == shownScreen) return
        shownScreen = screen
        // Home and pairing share the clipboard block, so whichever is showing takes it back.
        if (screen == UiSchema.HOME || screen == UiSchema.PAIRING) {
            adapters.getValue(screen).refresh()
            showClips()
        }
        lists.forEach { (name, list) -> list.visibility = gone(name == screen) }
        binding.contentScroll.visibility = gone(screen == SCREEN_SHOW_CODE)
        val visible = lists[screen] ?: binding.contentScroll
        (visible as? RecyclerView)?.scrollToPosition(0)
        if (fade != lastScreenKey) {
            lastScreenKey = fade
            visible.alpha = 0f
            visible.animate().alpha(1f).setDuration(220).start()
        }
    }

    private fun gone(visible: Boolean): Int = if (visible) View.VISIBLE else View.GONE

    private fun setupBottomNav() {
        binding.navHomeItem.setOnClickListener { selectBottomTab(R.id.nav_home) }
        binding.navFilesItem.setOnClickListener { selectBottomTab(R.id.nav_folders) }
        binding.navSettingsItem.setOnClickListener { selectBottomTab(R.id.nav_settings) }
        updateBottomNavSelection()
    }

    private fun selectBottomTab(tabId: Int) {
        if (pairedTab == tabId || !PairStore.isPaired(this)) return
        if (tabId == R.id.nav_folders && RemoteUi.tab(UiSchema.FILES).hidden) return
        currentFocus?.clearFocus()
        WindowCompat.getInsetsController(window, binding.root).hide(WindowInsetsCompat.Type.ime())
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
        val selectedIcon = theme.color("onPrimary")
        val unselectedIcon = theme.color("textMuted")
        val textColor = theme.color("text")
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
            item.pill.background = if (!selected) null else {
                selectedPill?.constantState?.newDrawable()?.mutate()?.apply { setTint(theme.color("primary")) }
            }
            item.icon.imageTintList = ColorStateList.valueOf(if (selected) selectedIcon else unselectedIcon)
            item.label.setTextColor(textColor)
            item.label.typeface = ThemeApplier.typeface(theme, bold = selected)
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
        val selectedBg = theme.color("primary")
        val selectedText = theme.color("onPrimary")
        val normalBg = theme.color("surface")
        val normalText = theme.color("textSecondary")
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
        binding.deviceNameEditButton.text = uiText(if (editingDeviceName) R.string.btn_save else R.string.btn_edit)
        validateDeviceName(showWarning = editingDeviceName)
    }

    private fun validateDeviceName(showWarning: Boolean): Boolean {
        val name = binding.deviceNameInput.text?.toString().orEmpty().trim()
        val valid = name.isNotEmpty() && name.length <= RayClipSettings.MAX_DEVICE_NAME_LENGTH
        binding.deviceNameLayout.error =
            if (showWarning && name.length > RayClipSettings.MAX_DEVICE_NAME_LENGTH)
                uiText(R.string.device_name_limit_warning)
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
                uiText(R.string.bubble_snoozed_body_indefinite)
            } else {
                uiText(R.string.bubble_snoozed_body_until, BubbleSnooze.returnTimeLabel(this, until))
            }
        }
    }

    private fun updateSnoozeDurationRow() {
        val bubbleOn = RayClipSettings.isBubbleEnabled(this) && BubbleOverlay.canDrawOverlays(this)
        binding.snoozeDurationRow.visibility = gone(bubbleOn)
        binding.snoozeDurationValue.text =
            BubbleSnooze.durationLabel(this, BubbleSnooze.durationMinutes(this))
    }

    private fun loadClips() {
        loadHistory({ ClipboardHistory.list(this) }) {
            clips = it
            showClips()
        }
    }

    private fun loadFiles() = loadHistory({ ReceivedFileHistory.list(this) }, ::showFiles)

    private fun <T> loadHistory(read: () -> T, show: (T) -> Unit) {
        if (historyLoader.isShutdown) return
        historyLoader.execute {
            val result = read()
            runOnUiThread { if (!isDestroyed) show(result) }
        }
    }

    private fun showClips() {
        val allEntries = clips ?: return
        val screen = shownScreen?.takeIf { it == UiSchema.HOME || it == UiSchema.PAIRING } ?: return
        val query = binding.clipboardSearchInput.text?.toString()?.trim().orEmpty()
        // Keep local clips accessible before pairing without an empty second dashboard.
        binding.clipboardHistoryBlock.visibility = gone(screen == UiSchema.HOME || allEntries.isNotEmpty())
        binding.clearClipboardButton.visibility = gone(
            allEntries.isNotEmpty() && query.isBlank() && "clear" !in clipsBlock.hidden
        )
        binding.clipboardSearchLayout.visibility = gone(
            (allEntries.isNotEmpty() || query.isNotEmpty()) && "search" !in clipsBlock.hidden
        )
        val entries = if (query.isBlank()) {
            allEntries
        } else {
            allEntries.filter { entry ->
                entry.text.contains(query, ignoreCase = true) ||
                    clipboardTime(entry.createdAtMillis).contains(query, ignoreCase = true)
            }
        }
        binding.clipboardHistoryEmpty.text = uiText(
            if (query.isBlank()) R.string.clipboard_history_empty else R.string.clipboard_history_no_results
        )
        binding.clipboardHistoryEmpty.visibility = gone(entries.isEmpty())
        adapters.getValue(screen).setRows("clipboard_history", clipRow, entries) { it.id }
    }

    private val clipRow = RowKind<ClipboardHistory.Entry>(
        create = { ItemClipBinding.inflate(layoutInflater, it, false).root },
        bind = { view, entry, _, theme ->
            val row = ItemClipBinding.bind(view)
            val look = RemoteUi.current.lists
            val fromMac = entry.source == ClipboardHistory.SOURCE_MAC
            row.clipIcon.setImageResource(
                UiAssets.ICONS.getValue(if (fromMac) look.macIcon else look.phoneIcon)
            )
            row.clipIcon.visibility = gone(look.clipIcon)
            row.clipTime.visibility = gone(look.clipTime)
            row.clipDelete.visibility = gone(look.clipDelete)
            row.clipText.maxLines = look.clipLines
            row.clipText.textSize = look.clipTextSize * theme.textScale / 100f
            // Only a few lines show, and measuring a huge clip would stall scrolling.
            row.clipText.text = entry.text.take(CLIP_PREVIEW_CHARS)
            row.clipTime.text = uiText(
                if (fromMac) R.string.clip_from_mac else R.string.clip_from_phone,
                clipboardTime(entry.createdAtMillis)
            )
            row.root.setOnClickListener { copyClipboardEntry(entry) }
            row.clipDelete.setOnClickListener { ClipboardHistory.delete(this, entry.id) }
        },
    )

    private fun copyClipboardEntry(entry: ClipboardHistory.Entry) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        clipboard.setPrimaryClip(ClipData.newPlainText("Rayclip", entry.text))
        toast(uiText(R.string.clipboard_history_copied))
    }

    private fun confirmClearClipboard() {
        AlertDialog.Builder(this)
            .setTitle(uiText(R.string.clear_clipboard_title))
            .setMessage(uiText(R.string.clear_clipboard_body))
            .setNegativeButton(uiText(R.string.btn_cancel), null)
            .setPositiveButton(uiText(R.string.clear_clipboard_confirm)) { _, _ -> clearClipboard() }
            .show()
            .applyRemoteStyle()
    }

    private fun clearClipboard() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            clipboardManager.clearPrimaryClip()
        } else {
            clipboardManager.setPrimaryClip(ClipData.newPlainText("Rayclip", ""))
        }
        ClipboardHistory.clear(this)
        clips = emptyList()
        showClips()
        toast(uiText(R.string.clear_clipboard_done))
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
        clipTimeFormat.format(Date(timeMillis))

    private fun showFiles(entries: List<ReceivedFileHistory.Entry>) {
        binding.emptyHistoryCard.visibility = gone(entries.isEmpty())
        binding.deleteHistoryButton.visibility =
            gone(entries.isNotEmpty() && "button" !in filesBlock.hidden)
        adapters.getValue(UiSchema.FILES).setRows("file_history", fileRow, entries) {
            "${it.uri}|${it.receivedAtMillis}"
        }
    }

    private val fileRow = RowKind<ReceivedFileHistory.Entry>(
        create = { ItemFileBinding.inflate(layoutInflater, it, false).root },
        bind = { view, entry, position, theme ->
            val row = ItemFileBinding.bind(view)
            row.fileBadge.text = fileBadge(entry.name, entry.mimeType)
            row.fileName.text = entry.name
            row.fileDetails.text = historySubtitle(entry)
            val look = RemoteUi.current.lists
            row.fileBadge.visibility = gone(look.fileBadge)
            row.fileDetails.visibility = gone(look.fileDetails)
            row.fileArrow.visibility = gone(look.fileArrow)
            row.root.background = groupedBackground(position, theme)
            row.root.setOnClickListener { openHistoryEntry(entry) }
        },
    )

    /** Rounds only the ends, so separate rows read as one card. */
    private fun groupedBackground(position: RowPosition, theme: UiTheme) = GradientDrawable().apply {
        val top = if (position.first) dp(theme.cardCorner).toFloat() else 0f
        val bottom = if (position.last) dp(theme.cardCorner).toFloat() else 0f
        setColor(theme.color("surface"))
        cornerRadii = floatArrayOf(top, top, top, top, bottom, bottom, bottom, bottom)
    }

    private fun historySubtitle(entry: ReceivedFileHistory.Entry): String {
        val size = if (entry.sizeBytes > 0) {
            Formatter.formatShortFileSize(this, entry.sizeBytes)
        } else {
            uiText(R.string.files_history_unknown_size)
        }
        return "${fileTimeFormat.format(Date(entry.receivedAtMillis))} · $size"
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
            .onFailure { toast(uiText(R.string.files_open_failed)) }
    }

    private fun deleteReceivedFileHistory() {
        ReceivedFileHistory.clear(this)
        toast(uiText(R.string.files_history_cleared))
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

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    private fun requestNotifPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = ContextCompat.checkSelfPermission(
            this, Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) notifPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    companion object {
        /** Runs an action that only the main screen can do, from anywhere in the app. */
        fun runFeature(context: Context, action: UiAction) {
            context.startActivity(
                Intent(context, MainActivity::class.java)
                    .putExtra(EXTRA_FEATURE, action.name)
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            )
        }

        /** A UiSchema tab name to show. */
        const val EXTRA_TAB = "tab"
        private const val EXTRA_FEATURE = "feature"
        private const val SCREEN_SHOW_CODE = "show_code"
        private const val CLIP_PREVIEW_CHARS = 600
        private const val OVERLAY_PERMISSION_WATCH_TIMEOUT_MS = 90_000L
        private const val BOTTOM_NAV_HORIZONTAL_PADDING_DP = 28
        private const val BOTTOM_NAV_TOP_PADDING_DP = 8
        private const val BOTTOM_NAV_BASE_BOTTOM_PADDING_DP = 8
    }
}

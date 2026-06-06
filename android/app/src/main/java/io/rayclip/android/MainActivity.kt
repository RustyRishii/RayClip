package io.rayclip.android

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.View
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import io.rayclip.android.api.RayClipApi
import io.rayclip.android.databinding.ActivityMainBinding
import io.rayclip.android.settings.PairStore
import io.rayclip.android.settings.Pairing
import io.rayclip.android.settings.RayClipSettings

class MainActivity : AppCompatActivity() {

    private lateinit var binding: ActivityMainBinding
    private lateinit var api: RayClipApi

    private enum class UiState { CHOOSE, SHOWING, ENTERING }
    private var uiState = UiState.CHOOSE

    private val pollHandler = Handler(Looper.getMainLooper())
    private var pollRunnable: Runnable? = null
    private var pendingPairing: RayClipApi.PairNew? = null
    private var lastScreenKey: String? = null
    private var pairedTab = R.id.nav_home

    // The Mac unpaired us while the app is open → snap back to the pairing screen.
    private val unpairReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            stopPolling()
            uiState = UiState.CHOOSE
            binding.codeInput.text?.clear()
            refreshUi()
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
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)
        api = RayClipApi(this)
        ViewCompat.setOnApplyWindowInsetsListener(binding.root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            view.setPadding(0, bars.top, 0, bars.bottom)
            insets
        }

        binding.deviceNameInput.setText(RayClipSettings.getDeviceName(this))

        binding.showCodeButton.setOnClickListener { onShowCode() }
        binding.enterCodeButton.setOnClickListener { uiState = UiState.ENTERING; refreshUi() }
        binding.cancelCodeButton.setOnClickListener { stopPolling(); uiState = UiState.CHOOSE; refreshUi() }
        binding.pairButton.setOnClickListener { onPair() }
        binding.backButton.setOnClickListener { uiState = UiState.CHOOSE; binding.codeInput.text?.clear(); refreshUi() }
        binding.unpairButton.setOnClickListener { onUnpair() }
        binding.whyPermissionsButton.setOnClickListener {
            startActivity(Intent(this, PermissionsActivity::class.java))
        }

        maybeShowOnboarding()

        binding.bubbleSwitch.setOnClickListener { onBubbleSwitchClicked() }
        binding.ignoreBatteryButton.setOnClickListener { requestIgnoreBattery() }
        binding.toggleSyncButton.setOnClickListener { onToggleSync() }

        binding.screenshotOff.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_OFF) }
        binding.screenshotOneTap.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_ONE_TAP) }
        binding.screenshotAuto.setOnClickListener { onScreenshotModeChosen(RayClipSettings.SCREENSHOT_AUTO) }
        binding.bottomNav.setOnItemSelectedListener { item ->
            pairedTab = item.itemId
            refreshPairedTab()
            true
        }

        requestNotifPermissionIfNeeded()
    }

    override fun onResume() {
        super.onResume()
        val filter = IntentFilter(ClipboardSyncService.ACTION_UNPAIRED)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(unpairReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(unpairReceiver, filter)
        }
        refreshUi()
    }

    /** Show the first-launch intro once, before the user has paired. */
    private fun maybeShowOnboarding() {
        if (!RayClipSettings.isOnboardingSeen(this) && !PairStore.isPaired(this)) {
            startActivity(Intent(this, OnboardingActivity::class.java))
        }
    }

    override fun onPause() {
        super.onPause()
        persistDeviceName()
        try { unregisterReceiver(unpairReceiver) } catch (_: Exception) {}
    }

    // ---------- pairing: show a code ----------

    private fun onShowCode() {
        persistDeviceName()
        binding.showCodeButton.isEnabled = false
        api.pairNew(RayClipSettings.getDeviceName(this)) { result ->
            runOnUiThread {
                binding.showCodeButton.isEnabled = true
                result.fold(
                    onSuccess = { pn ->
                        pendingPairing = pn
                        uiState = UiState.SHOWING
                        binding.codeText.text = spaced(pn.code)
                        refreshUi()
                        startPolling(pn)
                    },
                    onFailure = { toast(getString(R.string.pair_error_network)) }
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
                    toast(getString(R.string.pair_error_expired)); refreshUi()
                    return
                }
                api.pairStatus(pn.code, pn.roomToken) { result ->
                    runOnUiThread {
                        if (pendingPairing !== pn) return@runOnUiThread
                        val status = result.getOrNull()
                        if (status?.status == "claimed") {
                            completePairing(pn, status.peerDeviceName.ifEmpty { "Mac" })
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

    private fun completePairing(pn: RayClipApi.PairNew, peerName: String) {
        stopPolling()
        PairStore.save(this, Pairing(pn.roomId, pn.roomKey, pn.roomToken, peerName))
        RayClipSettings.setSyncEnabled(this, true)
        ClipboardSyncService.start(this)
        uiState = UiState.CHOOSE
        refreshUi()
    }

    // ---------- pairing: enter a code ----------

    private fun onPair() {
        val code = binding.codeInput.text?.toString()?.trim().orEmpty()
        if (code.length != 6) {
            toast(getString(R.string.pair_need_six)); return
        }
        persistDeviceName()
        binding.pairButton.isEnabled = false
        api.pairClaim(code, RayClipSettings.getDeviceName(this)) { result ->
            runOnUiThread {
                binding.pairButton.isEnabled = true
                result.fold(
                    onSuccess = { pc ->
                        PairStore.save(this, Pairing(pc.roomId, pc.roomKey, pc.roomToken,
                            pc.peerDeviceName.ifEmpty { "Mac" }))
                        RayClipSettings.setSyncEnabled(this, true)
                        ClipboardSyncService.start(this)
                        binding.codeInput.text?.clear()
                        uiState = UiState.CHOOSE
                        refreshUi()
                    },
                    onFailure = { toast(getString(R.string.pair_error_invalid)) }
                )
            }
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
        stopPolling()
        ClipboardSyncService.stop(this)
        PairStore.clear(this)
        uiState = UiState.CHOOSE
        pairedTab = R.id.nav_home
        refreshUi()
    }

    // ---------- paired controls ----------

    private fun onToggleSync() {
        val nowOn = !RayClipSettings.isSyncEnabled(this)
        RayClipSettings.setSyncEnabled(this, nowOn)
        if (nowOn) ClipboardSyncService.start(this) else ClipboardSyncService.stop(this)
        refreshUi()
    }

    private fun onBubbleSwitchClicked() {
        if (binding.bubbleSwitch.isChecked) {
            if (!BubbleOverlay.canDrawOverlays(this)) {
                toast(getString(R.string.btn_enable_overlay))
                overlayLauncher.launch(
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
                )
                binding.bubbleSwitch.isChecked = false
                return
            }
            enableBubble()
        } else {
            RayClipSettings.setBubbleEnabled(this, false)
            ClipboardSyncService.setBubble(this, false)
        }
        refreshUi()
    }

    private fun onOverlayPermissionResult() {
        if (BubbleOverlay.canDrawOverlays(this)) {
            binding.bubbleSwitch.isChecked = true
            enableBubble()
        }
        refreshUi()
    }

    private fun enableBubble() {
        RayClipSettings.setBubbleEnabled(this, true)
        ClipboardSyncService.start(this)
        ClipboardSyncService.setBubble(this, true)
    }

    private fun onScreenshotModeChosen(mode: String) {
        if (mode == RayClipSettings.SCREENSHOT_OFF) {
            RayClipSettings.setScreenshotMode(this, mode)
            ClipboardSyncService.start(this) // service re-reads mode and stops watching
            refreshUi()
            return
        }
        // One-tap / Auto need media-read permission.
        if (hasImagePermission()) {
            RayClipSettings.setScreenshotMode(this, mode)
            ClipboardSyncService.start(this)
        } else {
            pendingScreenshotMode = mode
            mediaPermissionLauncher.launch(imagePermission())
        }
        refreshUi()
    }

    private fun imagePermission(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
            Manifest.permission.READ_MEDIA_IMAGES
        else
            Manifest.permission.READ_EXTERNAL_STORAGE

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
            android.transition.TransitionManager.beginDelayedTransition(
                binding.root as android.view.ViewGroup,
                android.transition.AutoTransition().apply { duration = 220 }
            )
        }
        binding.chooseContainer.visibility = gone(!paired && uiState == UiState.CHOOSE)
        binding.showCodeContainer.visibility = gone(!paired && uiState == UiState.SHOWING)
        binding.enterCodeContainer.visibility = gone(!paired && uiState == UiState.ENTERING)
        binding.pairedContainer.visibility = gone(paired)
        binding.bottomNav.visibility = gone(paired)
        binding.deviceNameLayout.visibility = gone(!paired || pairedTab == R.id.nav_settings)

        if (paired) {
            val peer = PairStore.load(this)?.peerDeviceName.orEmpty()
            val syncOn = RayClipSettings.isSyncEnabled(this)
            binding.statusText.text = when {
                !syncOn -> getString(R.string.status_stopped)
                peer.isNotEmpty() -> getString(R.string.status_paired_with, peer)
                else -> getString(R.string.status_paired)
            }
            binding.toggleSyncButton.text =
                getString(if (syncOn) R.string.btn_stop else R.string.btn_start)
            binding.bubbleSwitch.isChecked =
                RayClipSettings.isBubbleEnabled(this) && BubbleOverlay.canDrawOverlays(this)
            // Reflect the saved screenshot mode (treat as Off if permission was revoked).
            val mode = RayClipSettings.getScreenshotMode(this)
            val effective = if (mode != RayClipSettings.SCREENSHOT_OFF && !hasImagePermission())
                RayClipSettings.SCREENSHOT_OFF else mode
            binding.screenshotModeGroup.check(
                when (effective) {
                    RayClipSettings.SCREENSHOT_ONE_TAP -> binding.screenshotOneTap.id
                    RayClipSettings.SCREENSHOT_AUTO -> binding.screenshotAuto.id
                    else -> binding.screenshotOff.id
                }
            )
            if (binding.bottomNav.selectedItemId != pairedTab) {
                binding.bottomNav.selectedItemId = pairedTab
            }
            refreshPairedTab()
            // Keep the receive service alive whenever paired + sync enabled.
            if (syncOn) ClipboardSyncService.start(this)
        } else {
            binding.statusText.text = getString(R.string.status_not_paired)
        }
    }

    private fun refreshPairedTab() {
        val paired = PairStore.isPaired(this)
        binding.homeTabContainer.visibility = gone(paired && pairedTab == R.id.nav_home)
        binding.foldersTabContainer.visibility = gone(paired && pairedTab == R.id.nav_folders)
        binding.historyTabContainer.visibility = gone(paired && pairedTab == R.id.nav_history)
        binding.settingsTabContainer.visibility = gone(paired && pairedTab == R.id.nav_settings)
        binding.deviceNameLayout.visibility = gone(!paired || pairedTab == R.id.nav_settings)
    }

    private fun gone(visible: Boolean): Int = if (visible) View.VISIBLE else View.GONE

    private fun persistDeviceName() {
        val name = binding.deviceNameInput.text?.toString().orEmpty().trim()
        if (name.isNotEmpty()) RayClipSettings.setDeviceName(this, name)
    }

    private fun spaced(code: String): String =
        if (code.length == 6) "${code.substring(0, 3)} ${code.substring(3)}" else code

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()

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
}

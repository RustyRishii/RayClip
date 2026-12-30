package com.rayclip.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import android.widget.Toast
import com.rayclip.app.api.RayClipApi
import com.rayclip.app.api.RayClipSseClient
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.tinted
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.Pairing
import com.rayclip.app.settings.RayClipSettings
import com.rayclip.app.util.RayClipCrypto
import java.security.MessageDigest

/**
 * Foreground service with two jobs:
 *
 *  1. RECEIVE — hold a persistent SSE stream to the server and write any
 *     incoming clip from another device to the local clipboard. (Writing
 *     the clipboard is permitted from the background; reading is not, which
 *     is why sending is handled by explicit one-tap triggers instead.)
 *
 *  2. BUBBLE — host the floating overlay button (if enabled) that the user
 *     taps to send their clipboard. The bubble can be snoozed for a
 *     user-chosen duration ([BubbleSnooze]; long-press it, drag it to the
 *     snooze target, or use the notification action) and auto-returns.
 *
 * Sending is NOT done here — it lives in [SendClipActivity] (bubble tap) and
 * [ProcessTextActivity] (text-selection toolbar), both of which run with
 * window focus so they can legally read the clipboard.
 */
class ClipboardSyncService : Service() {

    private lateinit var clipboard: ClipboardManager
    private lateinit var api: RayClipApi
    private val main = Handler(Looper.getMainLooper())
    private var sse: RayClipSseClient? = null
    private var bubble: BubbleOverlay? = null
    private var shownLook: Any? = null
    private val onUiPublished: () -> Unit = {
        refreshNotification()
        if (bubbleLook() != shownLook) {
            // Redraw with the new look, but only if it is on screen now.
            val visible = bubble?.isShowing == true
            hideBubble()
            bubble = null
            if (visible) showBubble()
        }
    }
    private var screenshotWatcher: ScreenshotWatcher? = null
    private var localFiles: LocalFileTransfer? = null
    private val unsnoozeRunnable = Runnable { onSnoozeElapsed() }
    private val clearFileSendMessageRunnable = Runnable {
        fileSendFinishedMessage = null
        refreshNotification()
    }

    private var pairing: Pairing? = null
    private var lastAppliedRemoteId = ""
    private var lastAppliedRemoteHash = ""
    private var lastAppliedRemoteAtMs = 0L
    private var fileSendActive = false
    private var fileSendProgress: LocalFileTransfer.FileSendProgress? = null
    private var fileSendFinishedMessage: String? = null

    // Battery reporting (so the Mac notch can show the phone's charge).
    private var lastBatteryPct = -1
    private var lastCharging: Boolean? = null
    private val batteryReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: Context?, intent: Intent?) { reportBattery(intent) }
    }

    private val screenOnReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: Context?, intent: Intent?) { recheckSnooze() }
    }

    override fun onCreate() {
        super.onCreate()
        clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        api = RayClipApi(this)
        localFiles = LocalFileTransfer(this)
        RemoteUi.observe(onUiPublished)
        // Sticky broadcast: registering returns the current battery immediately.
        val sticky = registerReceiver(batteryReceiver,
            android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        reportBattery(sticky)
        // System broadcasts; only deliverable to runtime-registered receivers.
        registerReceiver(screenOnReceiver, android.content.IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        })
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundCompat()

        when (intent?.action) {
            ACTION_SHOW_BUBBLE -> {
                clearSnooze()
                showBubble()
            }
            ACTION_HIDE_BUBBLE -> hideBubble()
            ACTION_SNOOZE_BUBBLE -> snoozeBubble()
            ACTION_BUBBLE_RESULT -> showBubbleResult(intent.getStringExtra(EXTRA_RESULT))
            ACTION_SEND_FILES -> sendFilesWithProgress(intent)
            ACTION_CANCEL_FILE_TRANSFER -> cancelFileTransfer()
            ACTION_SEND_SCREENSHOT -> intent.data?.let { uri ->
                ensureScreenshotWatcher().sendScreenshot(uri)
            }
        }

        startReceiver()
        if (RayClipSettings.isBubbleEnabled(this)) showBubbleIfDue()
        updateScreenshotWatcher()
        refreshNotification()

        return START_STICKY
    }

    override fun onDestroy() {
        super.onDestroy()
        RemoteUi.stopObserving(onUiPublished)
        sse?.stop()
        sse = null
        screenshotWatcher?.stop()
        screenshotWatcher = null
        localFiles?.stop()
        localFiles = null
        try { unregisterReceiver(batteryReceiver) } catch (_: Exception) {}
        try { unregisterReceiver(screenOnReceiver) } catch (_: Exception) {}
        main.removeCallbacks(unsnoozeRunnable)
        main.removeCallbacks(clearFileSendMessageRunnable)
        hideBubble()
        Log.d(TAG, "Service stopped.")
    }

    override fun onBind(intent: Intent?): IBinder? = null

    // ---------- receive (SSE -> clipboard) ----------

    private fun startReceiver() {
        if (sse != null) return
        val p = PairStore.load(this)
        if (p == null) {
            Log.w(TAG, "Not paired; receiver idle.")
            return
        }
        pairing = p
        localFiles?.start()
        sse = RayClipSseClient(p.roomId, p.roomToken, RayClipSettings.getDeviceId(this),
            object : RayClipSseClient.Listener {
                override fun onConnected() {
                    Analytics.track(Analytics.Event.SYNC_CONNECTED)
                    fetchLatestOnce()
                    // Re-post battery on every (re)connect so it survives server
                    // restarts — the server keeps status only in memory.
                    reportBatteryNow()
                }
                override fun onClip(clip: RayClipApi.Clip) = applyRemoteClip(clip)
                override fun onStatus(status: RayClipApi.Status) = applyRemoteStatus(status)
                override fun onUnpaired() = handleRemoteUnpair()
            }).also { it.start() }
        Log.d(TAG, "Receiver started for ${RayClipSettings.getDeviceId(this)}")
    }

    private fun applyRemoteStatus(status: RayClipApi.Status) {
        if (status.sourceDeviceId == RayClipSettings.getDeviceId(this)) return
        val cleanName = status.sourceDeviceName.trim()
        if (cleanName.isNotEmpty()) {
            PairStore.updatePeerDeviceName(this, cleanName)
        }
        if (cleanName.isNotEmpty() || status.battery != null) {
            sendBroadcast(Intent(ACTION_PAIRING_UPDATED).setPackage(packageName))
        }
    }

    /** On (re)connect, pull the latest clip once to catch anything missed while offline. */
    private fun fetchLatestOnce() {
        val p = pairing ?: return
        api.fetchLatest(p.roomId, p.roomToken) { result ->
            result.getOrNull()?.let { clip ->
                // Callback runs on the API thread; hop to main for the clipboard write.
                main.post { applyRemoteClip(clip) }
            }
        }
    }

    private fun applyRemoteClip(clip: RayClipApi.Clip) {
        val p = pairing ?: return
        if (clip.id.isEmpty() || clip.ciphertext.isEmpty()) return
        if (clip.id == lastAppliedRemoteId) return
        if (clip.sourceDeviceId == RayClipSettings.getDeviceId(this)) return
        val text = RayClipCrypto.decrypt(clip.ciphertext, p.roomKey)
        if (text.isNullOrEmpty()) {
            Log.w(TAG, "Could not decrypt incoming clip — key mismatch?")
            return
        }
        val hash = sha(text)
        val now = System.currentTimeMillis()
        if (hash == lastAppliedRemoteHash && now - lastAppliedRemoteAtMs < REMOTE_HASH_DEDUPE_WINDOW_MS) {
            lastAppliedRemoteId = clip.id
            return
        }
        val current = currentClipboardText()
        if (!current.isNullOrEmpty() && current == text) {
            lastAppliedRemoteId = clip.id
            lastAppliedRemoteHash = hash
            lastAppliedRemoteAtMs = now
            return
        }
        try {
            clipboard.setPrimaryClip(ClipData.newPlainText("Rayclip", text))
            ClipboardHistory.add(this, text, ClipboardHistory.SOURCE_MAC)
            Analytics.track(
                Analytics.Event.CLIP_RECEIVED,
                mapOf("content_type" to "text", "source" to "macos"),
            )
            lastAppliedRemoteId = clip.id
            lastAppliedRemoteHash = hash
            lastAppliedRemoteAtMs = now
            Log.d(TAG, "Applied remote clip from ${clip.sourceDeviceName} (${text.length} chars)")
        } catch (e: Exception) {
            Log.w(TAG, "Clipboard write failed: ${e.message}")
        }
    }

    private fun currentClipboardText(): String? = try {
        if (!clipboard.hasPrimaryClip()) null
        else clipboard.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()
    } catch (_: Exception) {
        null
    }

    private fun sha(text: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8))
        val out = StringBuilder(digest.size * 2)
        for (b in digest) out.append(String.format("%02x", b))
        return out.toString()
    }

    /** The Mac unpaired us — drop our pairing, notify the user, refresh the UI,
     *  and stop. */
    private fun handleRemoteUnpair() {
        if (!PairStore.isPaired(this)) return
        val peer = PairStore.load(this)?.peerDeviceName?.ifEmpty { uiText(R.string.peer_fallback) }
            ?: uiText(R.string.peer_fallback)
        PairStore.clear(this)
        RayClipSettings.setSyncEnabled(this, false)
        localFiles?.stop()
        postUnpairedNotification(peer)
        // Tell MainActivity (if open) to return to the pairing screen.
        sendBroadcast(Intent(ACTION_UNPAIRED).setPackage(packageName))
        stopSelf()
    }

    /** A standalone (non-foreground) notification announcing a remote unpair. */
    private fun postUnpairedNotification(peer: String) {
        ensureEventsChannel()
        val tap = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val n = Notification.Builder(this, EVENTS_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_rayclip)
            .tinted()
            .setContentTitle(uiText(R.string.notif_unpaired_title))
            .setContentText(uiText(R.string.notif_unpaired_body, peer))
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        getSystemService(NotificationManager::class.java).notify(NOTIF_UNPAIRED_ID, n)
    }

    private fun ensureEventsChannel() {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(EVENTS_CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    EVENTS_CHANNEL_ID,
                    uiText(R.string.notif_events_channel),
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "Pairing & connection alerts"
                }
            )
        }
    }

    // ---------- battery ----------

    /** Force a battery report regardless of the change-dedupe (used on (re)connect). */
    private fun reportBatteryNow() {
        lastBatteryPct = -1
        lastCharging = null
        reportBattery(registerReceiver(null,
            android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED)))
    }

    private fun reportBattery(intent: Intent?) {
        intent ?: return
        val level = intent.getIntExtra(android.os.BatteryManager.EXTRA_LEVEL, -1)
        val scale = intent.getIntExtra(android.os.BatteryManager.EXTRA_SCALE, -1)
        if (level < 0 || scale <= 0) return
        val pct = (level * 100) / scale
        val status = intent.getIntExtra(android.os.BatteryManager.EXTRA_STATUS, -1)
        val charging = status == android.os.BatteryManager.BATTERY_STATUS_CHARGING ||
            status == android.os.BatteryManager.BATTERY_STATUS_FULL

        // Only send when something actually changed (battery broadcasts are frequent).
        if (pct == lastBatteryPct && charging == lastCharging) return
        lastBatteryPct = pct
        lastCharging = charging
        val p = PairStore.load(this) ?: return
        api.postStatus(
            roomId = p.roomId, roomToken = p.roomToken,
            battery = pct, charging = charging,
            sourceDeviceId = RayClipSettings.getDeviceId(this),
            sourceDeviceName = RayClipSettings.getDeviceName(this),
        )
    }

    // ---------- screenshots ----------

    private fun ensureScreenshotWatcher(): ScreenshotWatcher =
        screenshotWatcher ?: ScreenshotWatcher(this, localFiles).also { screenshotWatcher = it }

    /** Start/stop the screenshot observer to match the current mode + permission. */
    private fun updateScreenshotWatcher() {
        val wantWatch = RayClipSettings.getScreenshotMode(this) != RayClipSettings.SCREENSHOT_OFF &&
            PairStore.isPaired(this) && hasImagePermission()
        if (wantWatch) {
            ensureScreenshotWatcher().start()
        } else {
            screenshotWatcher?.stop()
            screenshotWatcher = null
        }
    }

    private fun hasImagePermission(): Boolean {
        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            android.Manifest.permission.READ_MEDIA_IMAGES
        } else {
            android.Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return checkSelfPermission(perm) == android.content.pm.PackageManager.PERMISSION_GRANTED
    }

    private fun sendFilesWithProgress(intent: Intent?) {
        fileSendActive = true
        fileSendProgress = null
        fileSendFinishedMessage = null
        main.removeCallbacks(clearFileSendMessageRunnable)
        refreshNotification()
        localFiles?.sendFromIntent(intent, object : LocalFileTransfer.FileSendObserver {
            override fun onProgress(progress: LocalFileTransfer.FileSendProgress) {
                main.post {
                    fileSendActive = true
                    fileSendProgress = progress
                    fileSendFinishedMessage = null
                    refreshNotification()
                }
            }

            override fun onFinished(result: LocalFileTransfer.FileSendResult) {
                main.post {
                    fileSendActive = false
                    fileSendProgress = null
                    fileSendFinishedMessage = when (result) {
                        LocalFileTransfer.FileSendResult.SUCCESS -> null
                        LocalFileTransfer.FileSendResult.CANCELED -> uiText(R.string.notif_file_canceled)
                        LocalFileTransfer.FileSendResult.UNREACHABLE -> uiText(R.string.notif_file_unreachable)
                        LocalFileTransfer.FileSendResult.FAILED -> uiText(R.string.notif_file_failed)
                    }
                    if (fileSendFinishedMessage != null) {
                        main.removeCallbacks(clearFileSendMessageRunnable)
                        main.postDelayed(clearFileSendMessageRunnable, FILE_SEND_MESSAGE_MS)
                    }
                    refreshNotification()
                }
            }
        }) ?: run {
            fileSendActive = false
            fileSendFinishedMessage = uiText(R.string.notif_file_failed)
            refreshNotification()
        }
    }

    private fun cancelFileTransfer() {
        localFiles?.cancelActiveSend()
        fileSendActive = false
        fileSendProgress = null
        fileSendFinishedMessage = uiText(R.string.notif_file_canceled)
        main.removeCallbacks(clearFileSendMessageRunnable)
        main.postDelayed(clearFileSendMessageRunnable, FILE_SEND_MESSAGE_MS)
        refreshNotification()
    }

    // ---------- bubble + snooze ----------

    /** Show the bubble only if it isn't currently snoozed; otherwise re-arm the timer. */
    private fun showBubbleIfDue() {
        if (isSnoozed()) {
            scheduleUnsnooze()
            return
        }
        showBubble()
    }

    private fun showBubble() {
        if (!BubbleOverlay.canDrawOverlays(this)) {
            Log.w(TAG, "Overlay permission not granted; bubble not shown.")
            return
        }
        if (bubble == null) bubble = BubbleOverlay(this) { snoozeBubble() }
        bubble?.show()
        shownLook = bubbleLook()
    }

    private fun bubbleLook() = RemoteUi.current.let { it.bubble to it.theme }

    private fun hideBubble() {
        bubble?.hide()
    }

    private fun showBubbleResult(result: String?) {
        val kind = when (result) {
            RESULT_OK -> BubbleView.Result.OK
            RESULT_WARN -> BubbleView.Result.WARN
            else -> BubbleView.Result.FAIL
        }
        bubble?.showResult(kind)
    }

    private fun snoozeBubble() {
        val minutes = BubbleSnooze.durationMinutes(this)
        val until = BubbleSnooze.snoozeUntil(minutes, System.currentTimeMillis())
        RayClipSettings.setBubbleSnoozeUntil(this, until)
        hideBubble()
        scheduleUnsnooze()
        refreshNotification()
        val message = if (BubbleSnooze.isIndefinite(minutes)) {
            uiText(R.string.toast_snoozed_indefinite)
        } else {
            uiText(R.string.toast_snoozed, BubbleSnooze.durationLabel(this, minutes))
        }
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }

    private fun onSnoozeElapsed() {
        clearSnooze()
        if (RayClipSettings.isBubbleEnabled(this)) showBubble()
        refreshNotification()
    }

    /**
     * Arm the in-process timer for the end of the snooze. Handler delays use
     * uptime, which pauses in deep sleep, so long snoozes are also re-checked
     * against the wall clock whenever the screen turns on ([screenOnReceiver]).
     */
    private fun scheduleUnsnooze() {
        main.removeCallbacks(unsnoozeRunnable)
        val until = RayClipSettings.getBubbleSnoozeUntil(this)
        if (until <= 0L || BubbleSnooze.isIndefiniteUntil(until)) return
        val delay = (until - System.currentTimeMillis()).coerceAtLeast(0L)
        main.postDelayed(unsnoozeRunnable, delay)
    }

    /** Screen came on: end the snooze if its wall-clock time has passed, else re-arm the timer. */
    private fun recheckSnooze() {
        if (RayClipSettings.getBubbleSnoozeUntil(this) <= 0L) return
        if (isSnoozed()) scheduleUnsnooze() else onSnoozeElapsed()
    }

    private fun clearSnooze() {
        main.removeCallbacks(unsnoozeRunnable)
        RayClipSettings.setBubbleSnoozeUntil(this, 0L)
    }

    private fun isSnoozed(): Boolean =
        System.currentTimeMillis() < RayClipSettings.getBubbleSnoozeUntil(this)

    // ---------- foreground notification ----------

    private fun refreshNotification() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.notify(NOTIF_ID, buildNotification())
    }

    private fun startForegroundCompat() {
        ensureChannel()
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, notification)
        }
    }

    private fun buildNotification(): Notification {
        val snoozed = isSnoozed()
        val tap = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val progress = fileSendProgress
        val title = if (fileSendActive) uiText(R.string.notif_file_sending_title)
            else uiText(R.string.notif_title)
        val body = when {
            fileSendActive && progress != null && progress.fileCount > 1 ->
                uiText(R.string.notif_file_sending_body_many, progress.fileCount)
            fileSendActive && progress != null -> progress.currentName
            fileSendActive -> uiText(R.string.notif_file_sending_body_one)
            fileSendFinishedMessage != null -> fileSendFinishedMessage.orEmpty()
            snoozed -> snoozedNotificationBody()
            else -> uiText(R.string.notif_body)
        }
        val builder = Notification.Builder(this, NOTIF_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_rayclip)
            .tinted()
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(tap)
            .setOngoing(true)

        if (fileSendActive) {
            val percent = if (progress != null && progress.totalBytes > 0L) {
                ((progress.sentBytes * 100L) / progress.totalBytes).toInt().coerceIn(0, 100)
            } else {
                0
            }
            builder.setProgress(100, percent, false)
            builder.addAction(action(R.string.notif_file_cancel, ACTION_CANCEL_FILE_TRANSFER))
            return builder.build()
        }

        // Offer a snooze/show toggle only while the bubble feature is on.
        if (RayClipSettings.isBubbleEnabled(this)) {
            if (snoozed) {
                builder.addAction(action(uiText(R.string.notif_action_show), ACTION_SHOW_BUBBLE))
            } else {
                builder.addAction(action(snoozeActionLabel(), ACTION_SNOOZE_BUBBLE))
            }
        }
        return builder.build()
    }

    private fun snoozedNotificationBody(): String {
        val until = RayClipSettings.getBubbleSnoozeUntil(this)
        return if (BubbleSnooze.isIndefiniteUntil(until)) {
            uiText(R.string.notif_body_snoozed_indefinite)
        } else {
            uiText(R.string.notif_body_snoozed, BubbleSnooze.returnTimeLabel(this, until))
        }
    }

    private fun snoozeActionLabel(): String {
        val minutes = BubbleSnooze.durationMinutes(this)
        return if (BubbleSnooze.isIndefinite(minutes)) {
            uiText(R.string.notif_action_snooze_indefinite)
        } else {
            uiText(R.string.notif_action_snooze, BubbleSnooze.durationLabel(this, minutes))
        }
    }

    private fun action(labelRes: Int, action: String): Notification.Action =
        action(uiText(labelRes), action)

    private fun action(label: String, action: String): Notification.Action {
        val pi = PendingIntent.getForegroundService(
            this, action.hashCode(),
            Intent(this, ClipboardSyncService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return Notification.Action.Builder(
            Icon.createWithResource(this, R.drawable.ic_stat_rayclip),
            label,
            pi
        ).build()
    }

    private fun ensureChannel() {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(NOTIF_CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    NOTIF_CHANNEL_ID,
                    uiText(R.string.notif_channel),
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    setShowBadge(false)
                    description = "Background clipboard sync"
                }
            )
        }
    }

    companion object {
        private const val TAG = "RayclipSync"
        private const val REMOTE_HASH_DEDUPE_WINDOW_MS = 8_000L
        private const val NOTIF_ID = 4242
        private const val NOTIF_UNPAIRED_ID = 4243
        private const val NOTIF_CHANNEL_ID = "rayclip_sync"
        private const val EVENTS_CHANNEL_ID = "rayclip_events_default_v1"
        private const val FILE_SEND_MESSAGE_MS = 6_000L
        const val ACTION_UNPAIRED = "com.rayclip.app.UNPAIRED"
        const val ACTION_PAIRING_UPDATED = "com.rayclip.app.PAIRING_UPDATED"

        const val ACTION_SHOW_BUBBLE = "com.rayclip.app.SHOW_BUBBLE"
        const val ACTION_HIDE_BUBBLE = "com.rayclip.app.HIDE_BUBBLE"
        const val ACTION_SNOOZE_BUBBLE = "com.rayclip.app.SNOOZE_BUBBLE"
        const val ACTION_BUBBLE_RESULT = "com.rayclip.app.BUBBLE_RESULT"
        const val ACTION_SEND_SCREENSHOT = "com.rayclip.app.SEND_SCREENSHOT"
        const val ACTION_SEND_FILES = "com.rayclip.app.SEND_FILES"
        const val ACTION_CANCEL_FILE_TRANSFER = "com.rayclip.app.CANCEL_FILE_TRANSFER"
        const val EXTRA_RESULT = "result"
        const val RESULT_OK = "ok"
        const val RESULT_WARN = "warn"
        const val RESULT_FAIL = "fail"

        fun start(context: Context) = launch(context, null)

        fun stop(context: Context) {
            context.stopService(Intent(context, ClipboardSyncService::class.java))
        }

        fun setBubble(context: Context, show: Boolean) =
            launch(context, if (show) ACTION_SHOW_BUBBLE else ACTION_HIDE_BUBBLE)

        /** Called from the send paths to flash the bubble's delivery result. */
        fun notifyBubble(context: Context, result: String) {
            val intent = Intent(context, ClipboardSyncService::class.java)
                .setAction(ACTION_BUBBLE_RESULT)
                .putExtra(EXTRA_RESULT, result)
            startSafely(context, intent)
        }

        private fun launch(context: Context, action: String?) {
            val intent = Intent(context, ClipboardSyncService::class.java)
            if (action != null) intent.action = action
            startSafely(context, intent)
        }

        /**
         * Android 12+ throws [android.app.ForegroundServiceStartNotAllowedException]
         * when a foreground service is started from the background without an
         * exemption — e.g. from [BootReceiver] when the system delivers
         * BOOT_COMPLETED to a just-restarted app, which is exactly what happens
         * when a Quick Settings tile tap cold-starts the process. Uncaught, that
         * crashed the app, ate the tap, and made SystemUI disable the tile for a
         * while. Missing one start is harmless: the next foreground entry point
         * (app open, bubble tap, sync) starts the service again.
         */
        private fun startSafely(context: Context, intent: Intent) {
            try {
                context.startForegroundService(intent)
            } catch (e: IllegalStateException) {
                Log.w(TAG, "Foreground service start not allowed right now (${intent.action})", e)
            } catch (e: SecurityException) {
                Log.w(TAG, "Foreground service start rejected (${intent.action})", e)
            }
        }
    }
}

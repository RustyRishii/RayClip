package io.rayclip.android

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
import io.rayclip.android.api.RayClipApi
import io.rayclip.android.api.RayClipSseClient
import io.rayclip.android.settings.PairStore
import io.rayclip.android.settings.Pairing
import io.rayclip.android.settings.RayClipSettings
import io.rayclip.android.util.RayClipCrypto

/**
 * Foreground service with two jobs:
 *
 *  1. RECEIVE — hold a persistent SSE stream to the server and write any
 *     incoming clip from another device to the local clipboard. (Writing
 *     the clipboard is permitted from the background; reading is not, which
 *     is why sending is handled by explicit one-tap triggers instead.)
 *
 *  2. BUBBLE — host the floating overlay button (if enabled) that the user
 *     taps to send their clipboard. The bubble can be snoozed for 10 minutes
 *     (long-press it, or the notification action) and auto-returns.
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
    private var screenshotWatcher: ScreenshotWatcher? = null
    private val unsnoozeRunnable = Runnable { onSnoozeElapsed() }

    private var pairing: Pairing? = null
    private var lastAppliedRemoteId = ""

    // Peer presence (is the Mac connected to the relay right now). Debounced so a
    // brief SSE reconnect on the peer doesn't flap the status.
    private var peerOnline = true
    private val peerOfflineRunnable = Runnable { applyPeerOffline() }

    // Liveness heartbeat: ping the relay every 6s while paired so it (and the
    // Mac) can detect an abrupt disconnect via missed pings rather than a TCP
    // close, which a dropped network never sends.
    private val heartbeatRunnable = object : Runnable {
        override fun run() {
            val p = pairing ?: PairStore.load(this@ClipboardSyncService)
            if (p != null) {
                api.ping(p.roomId, p.roomToken, RayClipSettings.getDeviceId(this@ClipboardSyncService))
            }
            main.postDelayed(this, HEARTBEAT_MS)
        }
    }

    // Battery reporting (so the Mac notch can show the phone's charge).
    private var lastBatteryPct = -1
    private var lastCharging: Boolean? = null
    private val batteryReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: Context?, intent: Intent?) { reportBattery(intent) }
    }

    override fun onCreate() {
        super.onCreate()
        clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        api = RayClipApi(this)
        // Sticky broadcast: registering returns the current battery immediately.
        val sticky = registerReceiver(batteryReceiver,
            android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        reportBattery(sticky)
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
        sse?.stop()
        sse = null
        screenshotWatcher?.stop()
        screenshotWatcher = null
        try { unregisterReceiver(batteryReceiver) } catch (_: Exception) {}
        main.removeCallbacks(unsnoozeRunnable)
        main.removeCallbacks(peerOfflineRunnable)
        main.removeCallbacks(heartbeatRunnable)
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
        sse = RayClipSseClient(p.roomId, p.roomToken, RayClipSettings.getDeviceId(this),
            object : RayClipSseClient.Listener {
                override fun onConnected() {
                    fetchLatestOnce()
                    // Re-post battery on every (re)connect so it survives server
                    // restarts — the server keeps status only in memory.
                    reportBatteryNow()
                }
                override fun onClip(clip: RayClipApi.Clip) = applyRemoteClip(clip)
                override fun onUnpaired() = handleRemoteUnpair()
                override fun onPresence(peerOnline: Boolean) = handlePresence(peerOnline)
            }).also { it.start() }
        main.removeCallbacks(heartbeatRunnable)
        main.post(heartbeatRunnable)
        Log.d(TAG, "Receiver started for ${RayClipSettings.getDeviceId(this)}")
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
        try {
            clipboard.setPrimaryClip(ClipData.newPlainText("RayClip", text))
            lastAppliedRemoteId = clip.id
            Log.d(TAG, "Applied remote clip from ${clip.sourceDeviceName} (${text.length} chars)")
        } catch (e: Exception) {
            Log.w(TAG, "Clipboard write failed: ${e.message}")
        }
    }

    /** Peer connected/disconnected from the relay. Debounce the "offline" edge. */
    private fun handlePresence(online: Boolean) {
        main.removeCallbacks(peerOfflineRunnable)
        if (online) {
            if (!peerOnline) { peerOnline = true; refreshNotification() }
        } else {
            main.postDelayed(peerOfflineRunnable, PEER_OFFLINE_DEBOUNCE_MS)
        }
    }

    private fun applyPeerOffline() {
        if (!peerOnline) return
        peerOnline = false
        val peer = PairStore.load(this)?.peerDeviceName?.ifEmpty { getString(R.string.peer_fallback) }
            ?: getString(R.string.peer_fallback)
        Toast.makeText(this, getString(R.string.toast_peer_disconnected, peer), Toast.LENGTH_SHORT).show()
        refreshNotification()
    }

    /** The Mac unpaired us — drop our pairing, notify the user, refresh the UI,
     *  and stop. */
    private fun handleRemoteUnpair() {
        if (!PairStore.isPaired(this)) return
        val peer = PairStore.load(this)?.peerDeviceName?.ifEmpty { getString(R.string.peer_fallback) }
            ?: getString(R.string.peer_fallback)
        PairStore.clear(this)
        RayClipSettings.setSyncEnabled(this, false)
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
            .setSmallIcon(android.R.drawable.ic_menu_send)
            .setContentTitle(getString(R.string.notif_unpaired_title))
            .setContentText(getString(R.string.notif_unpaired_body, peer))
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
                    getString(R.string.notif_events_channel),
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply { description = "Pairing & connection alerts" }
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
        val p = PairStore.load(this) ?: return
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
        api.postStatus(
            roomId = p.roomId, roomToken = p.roomToken,
            battery = pct, charging = charging,
            sourceDeviceId = RayClipSettings.getDeviceId(this),
            sourceDeviceName = RayClipSettings.getDeviceName(this),
        )
    }

    // ---------- screenshots ----------

    private fun ensureScreenshotWatcher(): ScreenshotWatcher =
        screenshotWatcher ?: ScreenshotWatcher(this).also { screenshotWatcher = it }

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
        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
            android.Manifest.permission.READ_MEDIA_IMAGES
        else
            android.Manifest.permission.READ_EXTERNAL_STORAGE
        return checkSelfPermission(perm) == android.content.pm.PackageManager.PERMISSION_GRANTED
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
    }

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
        val until = System.currentTimeMillis() + SNOOZE_DURATION_MS
        RayClipSettings.setBubbleSnoozeUntil(this, until)
        hideBubble()
        scheduleUnsnooze()
        refreshNotification()
        Toast.makeText(this, getString(R.string.toast_snoozed), Toast.LENGTH_SHORT).show()
    }

    private fun onSnoozeElapsed() {
        clearSnooze()
        if (RayClipSettings.isBubbleEnabled(this)) showBubble()
        refreshNotification()
    }

    private fun scheduleUnsnooze() {
        main.removeCallbacks(unsnoozeRunnable)
        val delay = (RayClipSettings.getBubbleSnoozeUntil(this) - System.currentTimeMillis())
            .coerceAtLeast(0L)
        main.postDelayed(unsnoozeRunnable, delay)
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
        val body = when {
            !peerOnline -> {
                val peer = PairStore.load(this)?.peerDeviceName?.ifEmpty { getString(R.string.peer_fallback) }
                    ?: getString(R.string.peer_fallback)
                getString(R.string.notif_peer_disconnected, peer)
            }
            snoozed -> getString(R.string.notif_body_snoozed)
            else -> getString(R.string.notif_body)
        }
        val builder = Notification.Builder(this, NOTIF_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_send)
            .setContentTitle(getString(R.string.notif_title))
            .setContentText(body)
            .setContentIntent(tap)
            .setOngoing(true)

        // Offer a snooze/show toggle only while the bubble feature is on.
        if (RayClipSettings.isBubbleEnabled(this)) {
            if (snoozed) {
                builder.addAction(action(R.string.notif_action_show, ACTION_SHOW_BUBBLE))
            } else {
                builder.addAction(action(R.string.notif_action_snooze, ACTION_SNOOZE_BUBBLE))
            }
        }
        return builder.build()
    }

    private fun action(labelRes: Int, action: String): Notification.Action {
        val pi = PendingIntent.getForegroundService(
            this, action.hashCode(),
            Intent(this, ClipboardSyncService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return Notification.Action.Builder(
            Icon.createWithResource(this, android.R.drawable.ic_menu_recent_history),
            getString(labelRes),
            pi
        ).build()
    }

    private fun ensureChannel() {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(NOTIF_CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    NOTIF_CHANNEL_ID,
                    getString(R.string.notif_channel),
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    setShowBadge(false)
                    description = "Background clipboard sync"
                }
            )
        }
    }

    companion object {
        private const val TAG = "RayClipSync"
        private const val NOTIF_ID = 4242
        private const val NOTIF_UNPAIRED_ID = 4243
        private const val NOTIF_CHANNEL_ID = "rayclip_sync"
        private const val EVENTS_CHANNEL_ID = "rayclip_events"
        const val ACTION_UNPAIRED = "io.rayclip.android.UNPAIRED"
        private const val SNOOZE_DURATION_MS = 10 * 60 * 1000L
        private const val PEER_OFFLINE_DEBOUNCE_MS = 1500L
        private const val HEARTBEAT_MS = 6000L

        const val ACTION_SHOW_BUBBLE = "io.rayclip.android.SHOW_BUBBLE"
        const val ACTION_HIDE_BUBBLE = "io.rayclip.android.HIDE_BUBBLE"
        const val ACTION_SNOOZE_BUBBLE = "io.rayclip.android.SNOOZE_BUBBLE"
        const val ACTION_BUBBLE_RESULT = "io.rayclip.android.BUBBLE_RESULT"
        const val ACTION_SEND_SCREENSHOT = "io.rayclip.android.SEND_SCREENSHOT"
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
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        private fun launch(context: Context, action: String?) {
            val intent = Intent(context, ClipboardSyncService::class.java)
            if (action != null) intent.action = action
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }
    }
}

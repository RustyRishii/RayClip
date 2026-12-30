package com.rayclip.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import android.widget.Toast
import androidx.core.content.FileProvider
import com.rayclip.app.api.RayClipApi
import com.rayclip.app.remoteui.tinted
import com.rayclip.app.remoteui.uiQuantity
import com.rayclip.app.remoteui.uiText
import com.rayclip.app.settings.ClipboardHistory
import com.rayclip.app.settings.Pairing
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.RayClipSettings
import com.rayclip.app.settings.ReceivedFileHistory
import com.rayclip.app.util.RayClipCrypto
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.OutputStream
import java.io.RandomAccessFile
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** Bonjour/NSD + framed TCP transfer for files. Bytes never touch the relay. */
class LocalFileTransfer(private val context: Context) {
    private val app = context.applicationContext
    private val api = RayClipApi(app)
    private val nsd = app.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val wifi = app.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val power = app.getSystemService(Context.POWER_SERVICE) as PowerManager
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    private val io = Executors.newCachedThreadPool()

    @Volatile private var running = false
    @Volatile private var listenPort = LOCAL_PORT
    @Volatile private var activePairing: Pairing? = null
    private var serverSocket: ServerSocket? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var transferWifiLock: WifiManager.WifiLock? = null
    private var transferWakeLock: PowerManager.WakeLock? = null
    private val transferLockHolders = AtomicInteger(0)
    private var announceRunnable: Runnable? = null
    private val activeSendCanceled = AtomicBoolean(false)
    @Volatile private var activeSendSocket: Socket? = null

    data class FileSendProgress(
        val currentName: String,
        val fileIndex: Int,
        val fileCount: Int,
        val sentBytes: Long,
        val totalBytes: Long,
    )

    enum class FileSendResult {
        SUCCESS,
        CANCELED,
        UNREACHABLE,
        FAILED,
    }

    interface FileSendObserver {
        fun onProgress(progress: FileSendProgress)
        fun onFinished(result: FileSendResult)
    }

    fun start() {
        val pairing = PairStore.load(app) ?: return
        if (running) return
        running = true
        activePairing = pairing
        acquireMulticastLock()
        io.execute { startServer(pairing) }
        schedulePeerAnnouncement(immediate = true)
    }

    fun stop() {
        running = false
        activePairing = null
        try { serverSocket?.close() } catch (_: Exception) {}
        serverSocket = null
        registration?.let { runCatching { nsd.unregisterService(it) } }
        registration = null
        listenPort = LOCAL_PORT
        announceRunnable?.let { main.removeCallbacks(it) }
        announceRunnable = null
        releaseMulticastLock()
        forceReleaseTransferLocks()
        cancelActiveSend()
    }

    fun cancelActiveSend() {
        activeSendCanceled.set(true)
        runCatching { activeSendSocket?.close() }
        activeSendSocket = null
    }

    fun sendFromIntent(intent: Intent?, observer: FileSendObserver? = null) {
        val pairing = PairStore.load(app)
        if (pairing == null) {
            toast(app.uiText(R.string.toast_not_paired))
            observer?.onFinished(FileSendResult.FAILED)
            return
        }
        val uris = extractUris(intent).take(MAX_FILES)
        if (uris.isEmpty()) {
            toast(app.uiText(R.string.files_toast_none))
            observer?.onFinished(FileSendResult.FAILED)
            return
        }
        val fileCountBucket = Analytics.bucketCount(uris.size)
        Analytics.track(
            Analytics.Event.FILE_TRANSFER_ATTEMPTED,
            mapOf("file_count_bucket" to fileCountBucket),
        )
        toast(app.uiQuantity(R.plurals.files_toast_sending, uris.size, uris.size))
        activeSendCanceled.set(false)
        io.execute {
            acquireTransferLocks()
            val sources = prepareSources(uris)
            if (sources.isEmpty()) {
                releaseTransferLocks()
                toast(app.uiText(R.string.files_toast_failed))
                Analytics.track(
                    Analytics.Event.FILE_TRANSFER_RESULT,
                    mapOf("file_count_bucket" to fileCountBucket, "result" to "failed"),
                )
                observer?.onFinished(FileSendResult.FAILED)
                return@execute
            }
            sendFileSourcesWithRetry(pairing, sources, attempt = 0, observer = observer) { result ->
                try {
                    sources.forEach { it.cleanup?.invoke() }
                    when (result) {
                        FileSendResult.SUCCESS -> {
                            toast(app.uiQuantity(R.plurals.files_toast_sent, sources.size, sources.size))
                        }
                        FileSendResult.CANCELED -> toast(app.uiText(R.string.files_toast_canceled))
                        FileSendResult.UNREACHABLE -> toast(app.uiText(R.string.files_toast_same_wifi))
                        FileSendResult.FAILED -> toast(app.uiText(R.string.files_toast_failed))
                    }
                    Analytics.track(
                        Analytics.Event.FILE_TRANSFER_RESULT,
                        mapOf(
                            "file_count_bucket" to fileCountBucket,
                            "result" to result.name.lowercase(),
                        ),
                    )
                    observer?.onFinished(result)
                } finally {
                    activeSendSocket = null
                    releaseTransferLocks()
                }
            }
        }
    }

    fun sendScreenshot(bytes: ByteArray, name: String, mimeType: String, callback: (Boolean) -> Unit) {
        val pairing = PairStore.load(app)
        if (pairing == null || bytes.isEmpty()) {
            callback(false)
            return
        }

        io.execute {
            acquireTransferLocks()
            val source = cacheBytesForSend(
                bytes = bytes,
                name = name.ifBlank { "Rayclip Screenshot.png" },
                mime = mimeType.ifBlank { "image/png" },
                kind = KIND_SCREENSHOT,
            )
            if (source == null) {
                releaseTransferLocks()
                callback(false)
                return@execute
            }
            sendLowLatencyPayloadWithRetry(pairing, source, attempt = 0) { ok ->
                try {
                    source.cleanup?.invoke()
                    callback(ok)
                } finally {
                    releaseTransferLocks()
                }
            }
        }
    }

    fun sendClipboard(text: String, callback: (Boolean) -> Unit) {
        val pairing = PairStore.load(app)
        val bytes = text.toByteArray(Charsets.UTF_8)
        if (pairing == null || bytes.isEmpty() || bytes.size > MAX_CLIPBOARD_BYTES) {
            callback(false)
            return
        }
        io.execute {
            acquireTransferLocks()
            val source = cacheBytesForSend(
                bytes = bytes,
                name = "Clipboard.txt",
                mime = "text/plain; charset=utf-8",
                kind = KIND_CLIPBOARD,
            )
            if (source == null) {
                releaseTransferLocks()
                callback(false)
                return@execute
            }
            sendLowLatencyPayloadWithRetry(pairing, source, attempt = 0) { ok ->
                try {
                    source.cleanup?.invoke()
                    callback(ok)
                } finally {
                    releaseTransferLocks()
                }
            }
        }
    }

    private fun sendLowLatencyPayloadWithRetry(
        pairing: Pairing,
        source: FileSource,
        attempt: Int,
        callback: (Boolean) -> Unit,
    ) {
        val cachedPeer = loadCachedPeer(pairing)
        if (attempt == 0 && cachedPeer != null) {
            io.execute {
                val fromCache = sendSources(
                    peer = cachedPeer,
                    sources = listOf(source),
                    notifyUser = false,
                    requireAck = true,
                    connectTimeoutMs = FAST_CONNECT_TIMEOUT_MS,
                )
                if (fromCache) {
                    callback(true)
                    return@execute
                }
                clearCachedPeer(pairing.roomId)
                sendLowLatencyPayloadWithRetry(pairing, source, attempt = 1, callback = callback)
            }
            return
        }

        val scanDelay = if (attempt == 0) FAST_DISCOVERY_TIMEOUT_MS else PAYLOAD_RETRY_DISCOVERY_TIMEOUT_MS
        val connectTimeout = if (attempt == 0) FAST_CONNECT_TIMEOUT_MS else PAYLOAD_RETRY_CONNECT_TIMEOUT_MS
        discoverPeer(pairing, scanDelayMs = scanDelay) { peer ->
            if (peer == null) {
                if (attempt < MAX_PAYLOAD_RETRIES) {
                    main.postDelayed(
                        { sendLowLatencyPayloadWithRetry(pairing, source, attempt + 1, callback) },
                        PAYLOAD_RETRY_DELAY_MS,
                    )
                } else {
                    callback(false)
                }
                return@discoverPeer
            }
            io.execute {
                val ok = sendSources(
                    peer = peer,
                    sources = listOf(source),
                    notifyUser = false,
                    requireAck = true,
                    connectTimeoutMs = connectTimeout,
                )
                if (ok) {
                    callback(true)
                } else if (attempt < MAX_PAYLOAD_RETRIES) {
                    main.postDelayed(
                        { sendLowLatencyPayloadWithRetry(pairing, source, attempt + 1, callback) },
                        PAYLOAD_RETRY_DELAY_MS,
                    )
                } else {
                    callback(false)
                }
            }
        }
    }

    private fun startServer(pairing: Pairing) {
        try {
            val socket = try {
                ServerSocket(LOCAL_PORT)
            } catch (_: Exception) {
                ServerSocket(0)
            }
            serverSocket = socket
            listenPort = socket.localPort
            registerService(pairing.roomId, socket.localPort)
            announceLocalPeer(pairing)
            while (running) {
                val client = socket.accept()
                io.execute { handleIncoming(client) }
            }
        } catch (e: Exception) {
            if (running) Log.w(TAG, "Local receiver stopped: ${e.message}")
        }
    }

    private fun registerService(roomId: String, port: Int) {
        val info = NsdServiceInfo().apply {
            serviceName = "Rayclip-${RayClipSettings.getDeviceId(app)}"
            serviceType = SERVICE_TYPE
            this.port = port
            setAttribute("room", roomId)
            setAttribute("device", RayClipSettings.getDeviceId(app))
            setAttribute("name", RayClipSettings.getDeviceName(app))
            setAttribute("v", "1")
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(serviceInfo: NsdServiceInfo) {
                Log.d(TAG, "Local file receiver advertised on $port")
            }
            override fun onRegistrationFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                Log.w(TAG, "NSD registration failed: $errorCode")
            }
            override fun onServiceUnregistered(serviceInfo: NsdServiceInfo) {}
            override fun onUnregistrationFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {}
        }
        registration = listener
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun schedulePeerAnnouncement(immediate: Boolean) {
        announceRunnable?.let { main.removeCallbacks(it) }
        val task = object : Runnable {
            override fun run() {
                if (!running) return
                activePairing?.let { announceLocalPeer(it) }
                main.postDelayed(this, PEER_ANNOUNCE_INTERVAL_MS)
            }
        }
        announceRunnable = task
        if (immediate) {
            task.run()
        } else {
            main.postDelayed(task, PEER_ANNOUNCE_INTERVAL_MS)
        }
    }

    private fun announceLocalPeer(pairing: Pairing) {
        val addresses = localIPv4Addresses()
        if (addresses.isEmpty()) return
        api.postLocalPeer(
            roomId = pairing.roomId,
            roomToken = pairing.roomToken,
            deviceId = RayClipSettings.getDeviceId(app),
            deviceName = RayClipSettings.getDeviceName(app),
            port = listenPort,
            addresses = addresses,
        )
    }

    private fun discoverPeer(pairing: Pairing, scanDelayMs: Long = DISCOVERY_TIMEOUT_MS, callback: (Peer?) -> Unit) {
        announceLocalPeer(pairing)
        val done = AtomicBoolean(false)
        val fallbackStarted = AtomicBoolean(false)
        var discovery: NsdManager.DiscoveryListener? = null

        fun finish(peer: Peer?) {
            if (!done.compareAndSet(false, true)) return
            discovery?.let { runCatching { nsd.stopServiceDiscovery(it) } }
            if (peer != null) cachePeer(pairing, peer)
            callback(peer)
        }

        fun startFallbackLookup() {
            if (!fallbackStarted.compareAndSet(false, true)) return
            val racedDone = AtomicBoolean(false)
            val pending = AtomicInteger(2)

            fun resolve(peer: Peer?) {
                if (done.get()) return
                if (peer != null && racedDone.compareAndSet(false, true)) {
                    finish(peer)
                    return
                }
                if (pending.decrementAndGet() == 0 && racedDone.compareAndSet(false, true)) {
                    finish(null)
                }
            }

            val preferred = loadCachedPeer(pairing)?.host
            scanFixedPortPeer(preferredHost = preferred) { resolve(it) }
            fetchServerHintPeer(pairing) { resolve(it) }
        }

        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) { startFallbackLookup() }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onServiceLost(serviceInfo: NsdServiceInfo) {}

            override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                if (!matchesRayClipService(serviceInfo.serviceType)) return
                if (serviceInfo.serviceName.contains(RayClipSettings.getDeviceId(app))) return
                runCatching {
                    nsd.resolveService(serviceInfo, object : NsdManager.ResolveListener {
                        override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {}
                        override fun onServiceResolved(resolved: NsdServiceInfo) {
                            val attrs = resolved.attributes.mapValues { String(it.value, Charsets.UTF_8) }
                            if (attrs["room"] == pairing.roomId &&
                                attrs["device"] != RayClipSettings.getDeviceId(app) &&
                                resolved.host != null && resolved.port > 0) {
                                finish(Peer(resolved.host.hostAddress ?: return, resolved.port))
                            }
                        }
                    })
                }
            }
        }
        discovery = listener
        runCatching {
            nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
        }.onFailure {
            startFallbackLookup()
        }
        main.postDelayed({ startFallbackLookup() }, scanDelayMs)
    }

    private fun scanFixedPortPeer(preferredHost: String? = null, callback: (Peer?) -> Unit) {
        val candidates = prioritizeHosts(localSubnetCandidates(), preferredHost)
        if (candidates.isEmpty()) {
            callback(null)
            return
        }

        val done = AtomicBoolean(false)
        val remaining = AtomicInteger(candidates.size)
        candidates.forEach { host ->
            io.execute {
                if (done.get()) return@execute
                val found = try {
                    Socket().use { socket ->
                        socket.connect(InetSocketAddress(host, LOCAL_PORT), SCAN_TIMEOUT_MS)
                    }
                    true
                } catch (_: Exception) {
                    false
                }

                if (found && done.compareAndSet(false, true)) {
                    callback(Peer(host, LOCAL_PORT))
                } else if (remaining.decrementAndGet() == 0 && done.compareAndSet(false, true)) {
                    callback(null)
                }
            }
        }
    }

    private fun fetchServerHintPeer(pairing: Pairing, callback: (Peer?) -> Unit) {
        io.execute {
            val hinted = runCatching {
                api.fetchLocalPeer(
                    roomId = pairing.roomId,
                    roomToken = pairing.roomToken,
                    excludeDeviceId = RayClipSettings.getDeviceId(app),
                )
            }.getOrNull()
            val peer = hinted?.let { hint ->
                val own = localIPv4Addresses().toSet()
                val preferred = loadCachedPeer(pairing)?.host
                val orderedHosts = prioritizeHosts(hint.addresses, preferred)
                orderedHosts.firstNotNullOfOrNull { host ->
                    if (host in own) return@firstNotNullOfOrNull null
                    val reachable = try {
                        Socket().use { socket ->
                            socket.connect(InetSocketAddress(host, hint.port), SERVER_HINT_PROBE_TIMEOUT_MS)
                        }
                        true
                    } catch (_: Exception) {
                        false
                    }
                    if (reachable) Peer(host, hint.port) else null
                }
            }
            callback(peer)
        }
    }

    private fun sendSourcesWithRetry(pairing: Pairing, sources: List<FileSource>, attempt: Int,
                                     callback: (Boolean) -> Unit) {
        val cachedPeer = loadCachedPeer(pairing)
        if (attempt == 0 && cachedPeer != null) {
            io.execute {
                val fromCache = sendSources(
                    peer = cachedPeer,
                    sources = sources,
                    notifyUser = false,
                    requireAck = false,
                    connectTimeoutMs = CONNECT_TIMEOUT_MS,
                )
                if (fromCache) {
                    callback(true)
                    return@execute
                }
                clearCachedPeer(pairing.roomId)
                sendSourcesWithRetry(pairing, sources, attempt = 1, callback = callback)
            }
            return
        }

        val scanDelay = DISCOVERY_TIMEOUT_MS
        discoverPeer(pairing, scanDelayMs = scanDelay) { peer ->
            if (peer == null) {
                if (attempt < MAX_SEND_RETRIES) {
                    sendSourcesWithRetry(pairing, sources, attempt + 1, callback)
                } else {
                    callback(false)
                }
                return@discoverPeer
            }

            io.execute {
                val ok = sendSources(
                    peer,
                    sources,
                    notifyUser = false,
                    requireAck = false,
                    connectTimeoutMs = CONNECT_TIMEOUT_MS,
                )
                if (ok) {
                    callback(true)
                } else if (attempt < MAX_SEND_RETRIES) {
                    sendSourcesWithRetry(pairing, sources, attempt + 1, callback)
                } else {
                    callback(false)
                }
            }
        }
    }

    private fun sendFileSourcesWithRetry(
        pairing: Pairing,
        sources: List<FileSource>,
        attempt: Int,
        observer: FileSendObserver?,
        callback: (FileSendResult) -> Unit,
    ) {
        if (activeSendCanceled.get()) {
            callback(FileSendResult.CANCELED)
            return
        }
        val cachedPeer = loadCachedPeer(pairing)
        if (attempt == 0 && cachedPeer != null) {
            io.execute {
                val fromCache = sendFileSources(
                    peer = cachedPeer,
                    sources = sources,
                    connectTimeoutMs = CONNECT_TIMEOUT_MS,
                    observer = observer,
                )
                if (fromCache == FileSendResult.SUCCESS || fromCache == FileSendResult.CANCELED) {
                    callback(fromCache)
                    return@execute
                }
                clearCachedPeer(pairing.roomId)
                sendFileSourcesWithRetry(pairing, sources, attempt = 1, observer = observer, callback = callback)
            }
            return
        }

        discoverPeer(pairing, scanDelayMs = DISCOVERY_TIMEOUT_MS) { peer ->
            if (activeSendCanceled.get()) {
                callback(FileSendResult.CANCELED)
                return@discoverPeer
            }
            if (peer == null) {
                if (attempt < MAX_SEND_RETRIES) {
                    sendFileSourcesWithRetry(pairing, sources, attempt + 1, observer, callback)
                } else {
                    callback(FileSendResult.UNREACHABLE)
                }
                return@discoverPeer
            }

            io.execute {
                val result = sendFileSources(
                    peer = peer,
                    sources = sources,
                    connectTimeoutMs = CONNECT_TIMEOUT_MS,
                    observer = observer,
                )
                if (result == FileSendResult.SUCCESS || result == FileSendResult.CANCELED) {
                    callback(result)
                } else if (attempt < MAX_SEND_RETRIES) {
                    sendFileSourcesWithRetry(pairing, sources, attempt + 1, observer, callback)
                } else {
                    callback(FileSendResult.UNREACHABLE)
                }
            }
        }
    }

    private fun sendFileSources(
        peer: Peer,
        sources: List<FileSource>,
        connectTimeoutMs: Int,
        observer: FileSendObserver?,
    ): FileSendResult {
        val pairing = PairStore.load(app) ?: return FileSendResult.FAILED
        val totalBytes = sources.sumOf { it.size }
        var sentBytes = 0L
        return try {
            Socket().use { socket ->
                activeSendSocket = socket
                configureTransferSocket(socket)
                socket.connect(InetSocketAddress(peer.host, peer.port), connectTimeoutMs)
                val input = DataInputStream(socket.getInputStream())
                val out = DataOutputStream(socket.getOutputStream())
                // Keep Android -> Mac sends v1-compatible for tester builds where
                // the Mac app may not yet understand raw binary chunk frames.
                val useBinaryChunks = false
                val header = JSONObject()
                    .put("protocolVersion", if (useBinaryChunks) 2 else 1)
                    .put("roomId", pairing.roomId)
                    .put("sourceDeviceId", RayClipSettings.getDeviceId(app))
                    .put("sourceDeviceName", RayClipSettings.getDeviceName(app))
                    .put("fileCount", sources.size)
                    .put("totalBytes", totalBytes)
                    .put("fileResume", true)
                    .put("binaryChunks", useBinaryChunks)
                    .put(
                        "auth",
                        RayClipCrypto.fileTransferAuth(
                            roomId = pairing.roomId,
                            sourceDeviceId = RayClipSettings.getDeviceId(app),
                            sourceDeviceName = RayClipSettings.getDeviceName(app),
                            fileCount = sources.size,
                            totalBytes = totalBytes,
                            keyBase64url = pairing.roomKey,
                        ) ?: throw IllegalStateException("auth failed")
                    )
                writeFrame(out, header.toString().toByteArray(Charsets.UTF_8))

                val buffer = ByteArray(COMPAT_FILE_SEND_CHUNK_SIZE)
                sources.forEachIndexed { index, source ->
                    if (activeSendCanceled.get()) throw TransferCanceledException()
                    val metadata = JSONObject()
                        .put("name", source.name)
                        .put("size", source.size)
                        .put("mimeType", source.mimeType)
                        .put("kind", source.kind)
                        .put("transferId", source.transferId)
                    if (!source.relativePath.isNullOrBlank()) {
                        metadata.put("relativePath", source.relativePath)
                    }
                    val encryptedMeta = RayClipCrypto.encryptBytes(
                        metadata.toString().toByteArray(Charsets.UTF_8),
                        pairing.roomKey
                    ) ?: throw IllegalStateException("metadata encrypt failed")
                    writeFrame(out, encryptedMeta.toByteArray(Charsets.UTF_8))

                    val resume = JSONObject(String(readFrame(input), Charsets.UTF_8))
                    val resumeOffset = resume.optLong("resumeOffset", -1L)
                    if (resumeOffset < 0 || resumeOffset > source.size) {
                        throw IllegalStateException("invalid resume offset")
                    }

                    app.contentResolver.openInputStream(source.uri)?.use { fileInput ->
                        if (resumeOffset > 0 && !skipFully(fileInput, resumeOffset)) {
                            throw IllegalStateException("cannot seek to resume offset")
                        }
                        sentBytes += resumeOffset
                        var remaining = source.size - resumeOffset
                        observer?.onProgress(FileSendProgress(source.name, index + 1, sources.size, sentBytes, totalBytes))
                        while (remaining > 0) {
                            if (activeSendCanceled.get()) throw TransferCanceledException()
                            val read = fileInput.read(buffer, 0, minOf(buffer.size.toLong(), remaining).toInt())
                            if (read <= 0) break
                            val frame = if (useBinaryChunks) {
                                RayClipCrypto.encryptCombinedBytes(buffer, 0, read, pairing.roomKey)
                            } else {
                                RayClipCrypto.encryptBytes(buffer.copyOf(read), pairing.roomKey)
                                    ?.toByteArray(Charsets.UTF_8)
                            } ?: throw IllegalStateException("chunk encrypt failed")
                            writeFrame(out, frame)
                            remaining -= read.toLong()
                            sentBytes += read.toLong()
                            observer?.onProgress(FileSendProgress(source.name, index + 1, sources.size, sentBytes, totalBytes))
                        }
                    } ?: throw IllegalStateException("cannot open ${source.uri}")

                    val fileAck = JSONObject(String(readFrame(input), Charsets.UTF_8))
                    if (!fileAck.optBoolean("ok", false)) {
                        throw IllegalStateException("receiver did not ack file")
                    }
                }
                out.flush()
            }
            PairStore.load(app)?.let { cachePeer(it, peer) }
            FileSendResult.SUCCESS
        } catch (_: TransferCanceledException) {
            FileSendResult.CANCELED
        } catch (e: Exception) {
            Log.w(TAG, "File send failed: ${e.message}")
            if (activeSendCanceled.get()) FileSendResult.CANCELED else FileSendResult.FAILED
        } finally {
            activeSendSocket = null
        }
    }

    private fun sendSources(
        peer: Peer,
        sources: List<FileSource>,
        notifyUser: Boolean = true,
        requireAck: Boolean = false,
        connectTimeoutMs: Int = CONNECT_TIMEOUT_MS,
    ): Boolean {
        val pairing = PairStore.load(app) ?: return false
        val fileResume = sources.isNotEmpty() && sources.all { it.kind == KIND_FILE }
        return try {
            Socket().use { socket ->
                configureTransferSocket(socket)
                socket.connect(InetSocketAddress(peer.host, peer.port), connectTimeoutMs)
                val input = DataInputStream(socket.getInputStream())
                val out = DataOutputStream(socket.getOutputStream())
                val header = JSONObject()
                    .put("protocolVersion", 1)
                    .put("roomId", pairing.roomId)
                    .put("sourceDeviceId", RayClipSettings.getDeviceId(app))
                    .put("sourceDeviceName", RayClipSettings.getDeviceName(app))
                    .put("fileCount", sources.size)
                    .put("totalBytes", sources.sumOf { it.size })
                    .put("fileResume", fileResume)
                    .put(
                        "auth",
                        RayClipCrypto.fileTransferAuth(
                            roomId = pairing.roomId,
                            sourceDeviceId = RayClipSettings.getDeviceId(app),
                            sourceDeviceName = RayClipSettings.getDeviceName(app),
                            fileCount = sources.size,
                            totalBytes = sources.sumOf { it.size },
                            keyBase64url = pairing.roomKey,
                        ) ?: throw IllegalStateException("auth failed")
                    )
                writeFrame(out, header.toString().toByteArray(Charsets.UTF_8))

                val buffer = ByteArray(CHUNK_SIZE)
                for (source in sources) {
                    val metadata = JSONObject()
                        .put("name", source.name)
                        .put("size", source.size)
                        .put("mimeType", source.mimeType)
                        .put("kind", source.kind)
                        .put("transferId", source.transferId)
                    if (!source.relativePath.isNullOrBlank()) {
                        metadata.put("relativePath", source.relativePath)
                    }
                    val encryptedMeta = RayClipCrypto.encryptBytes(
                        metadata.toString().toByteArray(Charsets.UTF_8),
                        pairing.roomKey
                    ) ?: throw IllegalStateException("metadata encrypt failed")
                    writeFrame(out, encryptedMeta.toByteArray(Charsets.UTF_8))

                    var resumeOffset = 0L
                    if (fileResume && source.kind == KIND_FILE) {
                        val resume = JSONObject(String(readFrame(input), Charsets.UTF_8))
                        resumeOffset = resume.optLong("resumeOffset", -1L)
                        if (resumeOffset < 0 || resumeOffset > source.size) {
                            throw IllegalStateException("invalid resume offset")
                        }
                    }

                    app.contentResolver.openInputStream(source.uri)?.use { input ->
                        if (resumeOffset > 0 && !skipFully(input, resumeOffset)) {
                            throw IllegalStateException("cannot seek to resume offset")
                        }
                        var remaining = source.size - resumeOffset
                        while (true) {
                            val maxRead = if (remaining > 0) minOf(buffer.size.toLong(), remaining).toInt() else buffer.size
                            if (remaining == 0L) break
                            val read = input.read(buffer, 0, maxRead)
                            if (read <= 0) break
                            val chunk = buffer.copyOf(read)
                            val encrypted = RayClipCrypto.encryptBytes(chunk, pairing.roomKey)
                                ?: throw IllegalStateException("chunk encrypt failed")
                            writeFrame(out, encrypted.toByteArray(Charsets.UTF_8))
                            if (remaining > 0) remaining -= read.toLong()
                        }
                    } ?: throw IllegalStateException("cannot open ${source.uri}")

                    if (fileResume && source.kind == KIND_FILE) {
                        val fileAck = JSONObject(String(readFrame(input), Charsets.UTF_8))
                        if (!fileAck.optBoolean("ok", false)) {
                            throw IllegalStateException("receiver did not ack file")
                        }
                    }
                }
                out.flush()
                if (requireAck) {
                    socket.soTimeout = ACK_TIMEOUT_MS
                    val ack = JSONObject(String(readFrame(input), Charsets.UTF_8))
                    if (!ack.optBoolean("ok", false)) throw IllegalStateException("receiver did not ack")
                }
            }
            if (notifyUser) {
                toast(app.uiQuantity(R.plurals.files_toast_sent, sources.size, sources.size))
            }
            PairStore.load(app)?.let { cachePeer(it, peer) }
            true
        } catch (e: Exception) {
            Log.w(TAG, "File send failed: ${e.message}")
            if (notifyUser) toast(app.uiText(R.string.files_toast_failed))
            false
        }
    }

    private fun handleIncoming(socket: Socket) {
        acquireTransferLocks()
        try {
            socket.use {
                configureTransferSocket(it)
                val input = DataInputStream(it.getInputStream())
                val output = DataOutputStream(it.getOutputStream())
                val pairing = PairStore.load(app) ?: return
                val header = JSONObject(String(readFrame(input), Charsets.UTF_8))
                if (header.optString("roomId") != pairing.roomId) return
                if (header.optString("sourceDeviceId") == RayClipSettings.getDeviceId(app)) return
                val count = header.optInt("fileCount", 0)
                val fileResume = header.optBoolean("fileResume", false)
                val binaryChunks = header.optBoolean("binaryChunks", false)
                if (count <= 0 || count > MAX_FILES) return
                val expectedAuth = RayClipCrypto.fileTransferAuth(
                    roomId = header.optString("roomId"),
                    sourceDeviceId = header.optString("sourceDeviceId"),
                    sourceDeviceName = header.optString("sourceDeviceName"),
                    fileCount = count,
                    totalBytes = header.optLong("totalBytes", 0L),
                    keyBase64url = pairing.roomKey,
                )
                if (expectedAuth == null || expectedAuth != header.optString("auth")) return
                val saved = mutableListOf<ReceivedFile>()
                var shouldAck = false
                var receivedClipboard = false

                repeat(count) {
                    val metaBlob = String(readFrame(input), Charsets.UTF_8)
                    val metaBytes = RayClipCrypto.decryptBytes(metaBlob, pairing.roomKey) ?: return
                    val meta = JSONObject(String(metaBytes, Charsets.UTF_8))
                    val kind = meta.optString("kind", KIND_FILE)
                    val size = meta.optLong("size", 0L).coerceAtLeast(0L)
                    if (kind == KIND_CLIPBOARD) {
                        if (count != 1 || size > MAX_CLIPBOARD_BYTES) {
                            throw IllegalStateException("clipboard payload rejected")
                        }
                        val clipBytes = readPayloadBytes(input, size, pairing.roomKey)
                        val text = String(clipBytes, Charsets.UTF_8)
                        if (text.isEmpty()) throw IllegalStateException("empty clipboard payload")
                        applyIncomingClipboard(text)
                        receivedClipboard = true
                        shouldAck = true
                    } else if (fileResume && kind == KIND_FILE) {
                        if (size >= LARGE_FILE_DIRECT_WRITE_BYTES) {
                            saved.add(receiveLargeFileDirectly(input, output, meta, size, pairing, binaryChunks))
                            return@repeat
                        }

                        val transferId = meta.optString("transferId", "")
                        if (transferId.isBlank()) throw IllegalStateException("missing transfer id")
                        val partial = prepareIncomingPartial(transferId, size)
                            ?: throw IllegalStateException("cannot prepare partial file")
                        var resumeOffset = partial.length()
                        if (resumeOffset > size) {
                            partial.delete()
                            partial.createNewFile()
                            resumeOffset = 0L
                        }

                        writeFrame(output, JSONObject().put("resumeOffset", resumeOffset)
                            .toString().toByteArray(Charsets.UTF_8))
                        output.flush()

                        RandomAccessFile(partial, "rw").use { raf ->
                            raf.seek(resumeOffset)
                            var remaining = size - resumeOffset
                            while (remaining > 0) {
                                val chunk = decryptIncomingChunk(readFrame(input), pairing.roomKey, binaryChunks)
                                if (chunk.size > remaining) throw IllegalStateException("chunk overflow")
                                raf.write(chunk)
                                remaining -= chunk.size.toLong()
                            }
                        }

                        val received = finalizeIncomingPartial(
                            partial = partial,
                            name = meta.optString("name", "Rayclip File"),
                            mime = meta.optString("mimeType", "application/octet-stream"),
                            relativePath = meta.optString("relativePath", ""),
                            sizeBytes = size,
                        ) ?: throw IllegalStateException("could not finalize file")
                        saved.add(received)

                        writeFrame(output, JSONObject().put("ok", true).toString().toByteArray(Charsets.UTF_8))
                        output.flush()
                    } else {
                        val target = createOutputTarget(
                            meta.optString("name", "Rayclip File"),
                            meta.optString("mimeType", "application/octet-stream"),
                            meta.optString("relativePath", "")
                        )
                        var remaining = size
                        try {
                            target.output.use { out ->
                                while (remaining > 0) {
                                    val chunk = decryptIncomingChunk(readFrame(input), pairing.roomKey, binaryChunks)
                                    out.write(chunk)
                                    remaining -= chunk.size.toLong()
                                }
                            }
                            target.finish()
                            saved.add(ReceivedFile(target.name, target.uri, target.mimeType, size))
                        } catch (e: Exception) {
                            target.abort()
                            throw e
                        }
                    }
                }
                if (shouldAck) {
                    val ack = JSONObject().put("ok", true).toString().toByteArray(Charsets.UTF_8)
                    writeFrame(output, ack)
                    output.flush()
                }
                if (saved.isNotEmpty()) {
                    recordReceivedHistory(saved)
                    postReceivedNotification(saved)
                    toast(app.uiQuantity(R.plurals.files_toast_received, saved.size, saved.size))
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Incoming file transfer failed: ${e.message}")
        } finally {
            releaseTransferLocks()
        }
    }

    private fun prepareSources(uris: List<Uri>): List<FileSource> {
        val out = mutableListOf<FileSource>()
        for (uri in uris) {
            if (out.size >= MAX_FILES) break
            val treeSources = prepareTreeSources(uri, MAX_FILES - out.size)
            if (treeSources.isNotEmpty()) {
                out.addAll(treeSources)
                continue
            }
            val name = displayName(uri).ifEmpty { "Rayclip File" }
            val mime = app.contentResolver.getType(uri) ?: "application/octet-stream"
            val size = sizeOf(uri)
            val source = if (size >= 0) {
                FileSource(uri, name, size, mime, cleanup = null)
            } else {
                cacheUnknownSize(uri, name, mime)
            }
            if (source != null) out.add(source)
        }
        return out
    }

    private fun prepareTreeSources(uri: Uri, limit: Int): List<FileSource> {
        if (limit <= 0 || Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return emptyList()
        if (!DocumentsContract.isTreeUri(uri)) return emptyList()
        return runCatching {
            val rootName = sanitize(displayName(uri)).ifBlank { "Folder" }
            val rootDocId = DocumentsContract.getTreeDocumentId(uri)
            val out = mutableListOf<FileSource>()
            collectDocumentChildren(uri, rootDocId, rootName, out, limit)
            out
        }.getOrElse {
            Log.w(TAG, "Could not read shared folder: ${it.message}")
            emptyList()
        }
    }

    private fun collectDocumentChildren(
        treeUri: Uri,
        parentDocId: String,
        relativeRoot: String,
        out: MutableList<FileSource>,
        limit: Int,
    ) {
        if (out.size >= limit || Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
        )
        app.contentResolver.query(children, projection, null, null, null)?.use { cursor ->
            val idCol = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameCol = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeCol = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val sizeCol = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
            while (out.size < limit && cursor.moveToNext()) {
                if (idCol < 0) continue
                val docId = cursor.getString(idCol)
                val name = sanitize(if (nameCol >= 0) cursor.getString(nameCol) ?: "Rayclip File" else "Rayclip File")
                    .ifBlank { "Rayclip File" }
                val mime = if (mimeCol >= 0) {
                    cursor.getString(mimeCol) ?: "application/octet-stream"
                } else {
                    "application/octet-stream"
                }
                val childRelative = "$relativeRoot/$name"
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    collectDocumentChildren(treeUri, docId, childRelative, out, limit)
                    continue
                }
                val childUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                val size = if (sizeCol >= 0 && !cursor.isNull(sizeCol)) cursor.getLong(sizeCol) else sizeOf(childUri)
                val source = if (size >= 0) {
                    FileSource(childUri, name, size, mime, cleanup = null, relativePath = childRelative)
                } else {
                    cacheUnknownSize(childUri, name, mime, relativePath = childRelative)
                }
                if (source != null) out.add(source)
            }
        }
    }

    private fun cacheUnknownSize(
        uri: Uri,
        name: String,
        mime: String,
        relativePath: String? = null,
    ): FileSource? {
        return try {
            val dir = transferCacheDir("rayclip-share")
            val file = File.createTempFile("share-", "-" + sanitize(name), dir)
            val input = app.contentResolver.openInputStream(uri) ?: return null
            input.use { src ->
                FileOutputStream(file).use { output -> src.copyTo(output, COPY_BUFFER_SIZE) }
            }
            FileSource(Uri.fromFile(file), name, file.length(), mime, cleanup = { file.delete() },
                relativePath = relativePath)
        } catch (e: Exception) {
            null
        }
    }

    private fun cacheBytesForSend(bytes: ByteArray, name: String, mime: String, kind: String): FileSource? {
        return try {
            val dir = transferCacheDir("rayclip-share")
            val file = File.createTempFile("share-", "-" + sanitize(name), dir)
            file.writeBytes(bytes)
            FileSource(Uri.fromFile(file), name, file.length(), mime, cleanup = { file.delete() }, kind = kind)
        } catch (e: Exception) {
            Log.w(TAG, "Could not cache local payload: ${e.message}")
            null
        }
    }

    private fun readPayloadBytes(input: DataInputStream, size: Long, keyBase64url: String): ByteArray {
        val out = ByteArrayOutputStream(size.coerceAtMost(64 * 1024L).toInt())
        var remaining = size
        while (remaining > 0) {
            val chunkBlob = String(readFrame(input), Charsets.UTF_8)
            val chunk = RayClipCrypto.decryptBytes(chunkBlob, keyBase64url)
                ?: throw IllegalStateException("chunk decrypt failed")
            if (chunk.size > remaining) throw IllegalStateException("payload overflow")
            out.write(chunk)
            remaining -= chunk.size.toLong()
        }
        return out.toByteArray()
    }

    private fun decryptIncomingChunk(frame: ByteArray, keyBase64url: String, binaryChunks: Boolean): ByteArray {
        return if (binaryChunks) {
            RayClipCrypto.decryptCombinedBytes(frame, keyBase64url)
        } else {
            RayClipCrypto.decryptBytes(String(frame, Charsets.UTF_8), keyBase64url)
        } ?: throw IllegalStateException("chunk decrypt failed")
    }

    private fun receiveLargeFileDirectly(
        input: DataInputStream,
        output: DataOutputStream,
        meta: JSONObject,
        size: Long,
        pairing: Pairing,
        binaryChunks: Boolean,
    ): ReceivedFile {
        writeFrame(output, JSONObject().put("resumeOffset", 0L).toString().toByteArray(Charsets.UTF_8))
        output.flush()

        val target = createOutputTarget(
            meta.optString("name", "Rayclip File"),
            meta.optString("mimeType", "application/octet-stream"),
            meta.optString("relativePath", "")
        )
        var remaining = size
        try {
            target.output.use { out ->
                while (remaining > 0) {
                    val chunk = decryptIncomingChunk(readFrame(input), pairing.roomKey, binaryChunks)
                    if (chunk.size > remaining) throw IllegalStateException("chunk overflow")
                    out.write(chunk)
                    remaining -= chunk.size.toLong()
                }
                out.flush()
            }
            target.finish()
            writeFrame(output, JSONObject().put("ok", true).toString().toByteArray(Charsets.UTF_8))
            output.flush()
            return ReceivedFile(target.name, target.uri, target.mimeType, size)
        } catch (e: Exception) {
            target.abort()
            throw e
        }
    }

    private fun skipFully(input: java.io.InputStream, bytes: Long): Boolean {
        var remaining = bytes
        while (remaining > 0) {
            val skipped = input.skip(remaining)
            if (skipped > 0) {
                remaining -= skipped
                continue
            }
            val b = input.read()
            if (b == -1) return false
            remaining -= 1
        }
        return true
    }

    private fun applyIncomingClipboard(text: String) {
        val clipboard = app.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        clipboard.setPrimaryClip(ClipData.newPlainText("Rayclip", text))
        ClipboardHistory.add(app, text, ClipboardHistory.SOURCE_MAC)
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
        return out.toList()
    }

    private fun displayName(uri: Uri): String {
        app.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) return c.getString(0).orEmpty() }
        return uri.lastPathSegment?.substringAfterLast('/') ?: "Rayclip File"
    }

    private fun sizeOf(uri: Uri): Long {
        app.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)
            ?.use { c -> if (c.moveToFirst() && !c.isNull(0)) return c.getLong(0) }
        return -1
    }

    private fun createOutputTarget(name: String, mime: String, relativePath: String? = null): OutputTarget {
        val pathParts = relativePath.orEmpty()
            .split('/')
            .map { sanitize(it) }
            .filter { it.isNotEmpty() }
        val cleanName = (pathParts.lastOrNull() ?: sanitize(name)).ifEmpty { "Rayclip File" }
        val subPath = pathParts.dropLast(1).joinToString("/")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, cleanName)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH,
                    Environment.DIRECTORY_DOWNLOADS + "/Rayclip" +
                        if (subPath.isBlank()) "" else "/$subPath")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = app.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("cannot create download")
            val out = app.contentResolver.openOutputStream(uri)
                ?: throw IllegalStateException("cannot open download")
            return OutputTarget(cleanName, uri, mime, out,
                finish = {
                    val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    app.contentResolver.update(uri, done, null, null)
                },
                abort = { runCatching { app.contentResolver.delete(uri, null, null) } })
        }

        val dir = File(app.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "Rayclip" +
            if (subPath.isBlank()) "" else "/$subPath").apply { mkdirs() }
        var file = File(dir, cleanName)
        val ext = file.extension
        val base = file.nameWithoutExtension
        var i = 2
        while (file.exists()) {
            file = File(dir, if (ext.isEmpty()) "$base $i" else "$base $i.$ext")
            i += 1
        }
        val uri = FileProvider.getUriForFile(app, "${app.packageName}.files", file)
        return OutputTarget(file.name, uri, mime, FileOutputStream(file), finish = {}, abort = { file.delete() })
    }

    private fun prepareIncomingPartial(transferId: String, expectedSize: Long): File? {
        return try {
            val dir = transferCacheDir("rayclip-partials")
            val safeId = sanitize(transferId).ifBlank { return null }
            val part = File(dir, "$safeId.part")
            if (!part.exists()) {
                part.createNewFile()
            } else if (part.length() > expectedSize) {
                part.delete()
                part.createNewFile()
            }
            val remainingBytes = (expectedSize - part.length()).coerceAtLeast(0L)
            if (remainingBytes > 0 && dir.usableSpace < remainingBytes + MIN_TRANSFER_FREE_BYTES) {
                Log.w(TAG, "Not enough temp storage for incoming file: need=$remainingBytes usable=${dir.usableSpace}")
                return null
            }
            part
        } catch (_: Exception) {
            null
        }
    }

    private fun finalizeIncomingPartial(
        partial: File,
        name: String,
        mime: String,
        relativePath: String? = null,
        sizeBytes: Long,
    ): ReceivedFile? {
        return try {
            val target = createOutputTarget(name, mime, relativePath)
            FileInputStream(partial).use { input ->
                target.output.use { out -> input.copyTo(out, COPY_BUFFER_SIZE) }
            }
            target.finish()
            partial.delete()
            ReceivedFile(target.name, target.uri, target.mimeType, sizeBytes)
        } catch (_: Exception) {
            null
        }
    }

    private fun recordReceivedHistory(files: List<ReceivedFile>) {
        val now = System.currentTimeMillis()
        ReceivedFileHistory.addAll(app, files.map { file ->
            ReceivedFileHistory.Entry(
                name = file.name,
                uri = file.uri.toString(),
                mimeType = file.mimeType,
                sizeBytes = file.sizeBytes,
                receivedAtMillis = now,
            )
        })
    }

    private fun postReceivedNotification(files: List<ReceivedFile>) {
        val nm = app.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(EVENTS_CHANNEL_ID) == null) {
            nm.createNotificationChannel(NotificationChannel(
                EVENTS_CHANNEL_ID,
                app.uiText(R.string.notif_events_channel),
                NotificationManager.IMPORTANCE_DEFAULT
            ))
        }
        val title = app.uiQuantity(R.plurals.files_notif_received_title, files.size, files.size)
        val body = files.take(2).joinToString(", ") { it.name } + if (files.size > 2) "..." else ""
        val openIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(files.first().uri, files.first().mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val tap = PendingIntent.getActivity(
            app,
            files.first().uri.hashCode(),
            openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val notification = Notification.Builder(app, EVENTS_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_rayclip)
            .tinted()
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        nm.notify(NOTIF_RECEIVED_ID, notification)
    }

    private fun writeFrame(out: DataOutputStream, payload: ByteArray) {
        require(payload.size in 1..MAX_FRAME_SIZE)
        out.writeInt(payload.size)
        out.write(payload)
    }

    private fun readFrame(input: DataInputStream): ByteArray {
        val len = input.readInt()
        require(len in 1..MAX_FRAME_SIZE)
        val bytes = ByteArray(len)
        input.readFully(bytes)
        return bytes
    }

    private fun configureTransferSocket(socket: Socket) {
        runCatching { socket.tcpNoDelay = true }
        runCatching { socket.keepAlive = true }
        runCatching { socket.sendBufferSize = SOCKET_BUFFER_SIZE }
        runCatching { socket.receiveBufferSize = SOCKET_BUFFER_SIZE }
        socket.soTimeout = SOCKET_TIMEOUT_MS
    }

    private fun transferCacheDir(name: String): File {
        val base = listOfNotNull(app.externalCacheDir, app.cacheDir)
            .maxByOrNull { it.usableSpace }
            ?: app.cacheDir
        return File(base, name).apply { mkdirs() }
    }

    private fun toast(text: String) {
        main.post { Toast.makeText(app, text, Toast.LENGTH_SHORT).show() }
    }

    private fun acquireMulticastLock() {
        if (multicastLock?.isHeld == true) return
        multicastLock = wifi.createMulticastLock("rayclip-local-files").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    private fun releaseMulticastLock() {
        multicastLock?.let { lock ->
            if (lock.isHeld) runCatching { lock.release() }
        }
        multicastLock = null
    }

    @Synchronized
    private fun acquireTransferLocks() {
        if (transferLockHolders.getAndIncrement() > 0) return
        transferWifiLock = runCatching {
            wifi.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "rayclip-active-transfer").apply {
                setReferenceCounted(false)
                acquire()
            }
        }.onFailure { Log.w(TAG, "Could not acquire Wi-Fi transfer lock: ${it.message}") }
            .getOrNull()
        transferWakeLock = runCatching {
            power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "${app.packageName}:rayclip-transfer").apply {
                setReferenceCounted(false)
                acquire(TRANSFER_LOCK_TIMEOUT_MS)
            }
        }.onFailure { Log.w(TAG, "Could not acquire wake transfer lock: ${it.message}") }
            .getOrNull()
    }

    @Synchronized
    private fun releaseTransferLocks() {
        val left = transferLockHolders.decrementAndGet()
        if (left > 0) return
        if (left < 0) transferLockHolders.set(0)
        transferWifiLock?.let { lock ->
            if (lock.isHeld) runCatching { lock.release() }
        }
        transferWakeLock?.let { lock ->
            if (lock.isHeld) runCatching { lock.release() }
        }
        transferWifiLock = null
        transferWakeLock = null
    }

    @Synchronized
    private fun forceReleaseTransferLocks() {
        transferLockHolders.set(0)
        transferWifiLock?.let { lock ->
            if (lock.isHeld) runCatching { lock.release() }
        }
        transferWakeLock?.let { lock ->
            if (lock.isHeld) runCatching { lock.release() }
        }
        transferWifiLock = null
        transferWakeLock = null
    }

    private fun matchesRayClipService(type: String): Boolean =
        type.trimEnd('.').lowercase().startsWith("_rayclip._tcp")

    private fun cachePeer(pairing: Pairing, peer: Peer) {
        val prefs = app.getSharedPreferences(LOCAL_PEER_PREFS, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_PEER_ROOM_ID, pairing.roomId)
            .putString(KEY_PEER_HOST, peer.host)
            .putInt(KEY_PEER_PORT, peer.port)
            .apply()
    }

    private fun loadCachedPeer(pairing: Pairing): Peer? {
        val prefs = app.getSharedPreferences(LOCAL_PEER_PREFS, Context.MODE_PRIVATE)
        val room = prefs.getString(KEY_PEER_ROOM_ID, null)
        if (room != pairing.roomId) return null
        val host = prefs.getString(KEY_PEER_HOST, null)?.trim().orEmpty()
        val port = prefs.getInt(KEY_PEER_PORT, -1)
        if (host.isEmpty() || port !in 1..65535) return null
        return Peer(host, port)
    }

    private fun clearCachedPeer(roomId: String? = null) {
        val prefs = app.getSharedPreferences(LOCAL_PEER_PREFS, Context.MODE_PRIVATE)
        if (roomId != null) {
            val existingRoom = prefs.getString(KEY_PEER_ROOM_ID, null)
            if (existingRoom != roomId) return
        }
        prefs.edit().remove(KEY_PEER_ROOM_ID).remove(KEY_PEER_HOST).remove(KEY_PEER_PORT).apply()
    }

    private fun prioritizeHosts(hosts: List<String>, preferredHost: String?): List<String> {
        val out = LinkedHashSet<String>()
        preferredHost?.trim()?.takeIf { it.isNotEmpty() }?.let(out::add)
        hosts.forEach { raw ->
            val host = raw.trim()
            if (host.isNotEmpty()) out.add(host)
        }
        return out.toList()
    }

    private fun localSubnetCandidates(): List<String> {
        val own = localIPv4Addresses().toSet()
        val seen = LinkedHashSet<String>()
        own.forEach { ip ->
            val parts = ip.split('.').mapNotNull { it.toIntOrNull() }
            if (parts.size == 4) {
                val prefix = "${parts[0]}.${parts[1]}.${parts[2]}"
                for (host in 1..254) {
                    val candidate = "$prefix.$host"
                    if (candidate !in own) seen.add(candidate)
                }
            }
        }
        return seen.toList()
    }

    private fun localIPv4Addresses(): List<String> = try {
        NetworkInterface.getNetworkInterfaces().asSequence()
            .filter { it.isUp && !it.isLoopback }
            .flatMap { it.inetAddresses.asSequence() }
            .filterIsInstance<Inet4Address>()
            .filter { !it.isLoopbackAddress && !it.isLinkLocalAddress }
            .map { it.hostAddress }
            .toList()
    } catch (_: Exception) {
        emptyList()
    }

    private fun sanitize(name: String): String =
        name.replace('/', '-').replace('\\', '-').replace(':', '-').trim()

    private data class Peer(val host: String, val port: Int)
    private data class FileSource(
        val uri: Uri,
        val name: String,
        val size: Long,
        val mimeType: String,
        val cleanup: (() -> Unit)?,
        val kind: String = KIND_FILE,
        val transferId: String = UUID.randomUUID().toString(),
        val relativePath: String? = null,
    )
    private data class OutputTarget(
        val name: String,
        val uri: Uri,
        val mimeType: String,
        val output: OutputStream,
        val finish: () -> Unit,
        val abort: () -> Unit,
    )
    private data class ReceivedFile(
        val name: String,
        val uri: Uri,
        val mimeType: String,
        val sizeBytes: Long,
    )
    private class TransferCanceledException : Exception()

    companion object {
        private const val TAG = "RayclipFiles"
        private const val SERVICE_TYPE = "_rayclip._tcp."
        private const val LOCAL_PORT = 47857
        private const val MAX_FILES = 25
        private const val MAX_CLIPBOARD_BYTES = 256 * 1024
        private const val KIND_FILE = "file"
        private const val KIND_CLIPBOARD = "clipboard"
        private const val KIND_SCREENSHOT = "screenshot"
        private const val CHUNK_SIZE = 4 * 1024 * 1024
        private const val COMPAT_FILE_SEND_CHUNK_SIZE = 2 * 1024 * 1024
        private const val COPY_BUFFER_SIZE = 1024 * 1024
        private const val MAX_FRAME_SIZE = 8 * 1024 * 1024
        private const val SOCKET_BUFFER_SIZE = 4 * 1024 * 1024
        private const val LARGE_FILE_DIRECT_WRITE_BYTES = 128L * 1024L * 1024L
        private const val DISCOVERY_TIMEOUT_MS = 900L
        private const val FAST_DISCOVERY_TIMEOUT_MS = 250L
        private const val PAYLOAD_RETRY_DISCOVERY_TIMEOUT_MS = 300L
        private const val PAYLOAD_RETRY_DELAY_MS = 80L
        private const val SCAN_TIMEOUT_MS = 350
        private const val SERVER_HINT_PROBE_TIMEOUT_MS = 700
        private const val PEER_ANNOUNCE_INTERVAL_MS = 25_000L
        private const val CONNECT_TIMEOUT_MS = 2_500
        private const val FAST_CONNECT_TIMEOUT_MS = 900
        private const val PAYLOAD_RETRY_CONNECT_TIMEOUT_MS = 900
        private const val MAX_SEND_RETRIES = 5
        private const val MAX_PAYLOAD_RETRIES = 2
        private const val ACK_TIMEOUT_MS = 5_000
        private const val SOCKET_TIMEOUT_MS = 30 * 60 * 1000
        private const val TRANSFER_LOCK_TIMEOUT_MS = 2 * 60 * 60 * 1000L
        private const val MIN_TRANSFER_FREE_BYTES = 32L * 1024L * 1024L
        private const val EVENTS_CHANNEL_ID = "rayclip_file_transfers_default_v1"
        private const val NOTIF_RECEIVED_ID = 4244
        private const val LOCAL_PEER_PREFS = "rayclip_local_peer_cache"
        private const val KEY_PEER_ROOM_ID = "room_id"
        private const val KEY_PEER_HOST = "host"
        private const val KEY_PEER_PORT = "port"
    }
}

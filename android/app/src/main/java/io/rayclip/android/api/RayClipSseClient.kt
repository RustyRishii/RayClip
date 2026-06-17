package io.rayclip.android.api

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.rayclip.android.RayClipConfig
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Persistent SSE connection to a room's /events stream for the receive
 * direction. The server pushes encrypted clip blobs; decryption happens in the
 * caller. Auto-reconnects with backoff (1s -> 30s); 60s read timeout against
 * the 25s server keep-alive.
 */
class RayClipSseClient(
    private val roomId: String,
    private val roomToken: String,
    private val deviceId: String,
    private val listener: Listener,
) {
    interface Listener {
        fun onConnected()
        fun onClip(clip: RayClipApi.Clip)
        fun onStatus(status: RayClipApi.Status) {}
        fun onUnpaired()
    }

    private val main = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val running = AtomicBoolean(false)

    @Volatile private var currentConnection: HttpURLConnection? = null

    fun start() {
        if (!running.compareAndSet(false, true)) return
        executor.execute { loop() }
    }

    fun stop() {
        if (!running.compareAndSet(true, false)) return
        try { currentConnection?.disconnect() } catch (_: Exception) {}
        executor.shutdownNow()
    }

    private fun loop() {
        var backoff = BASE_BACKOFF_MS
        while (running.get()) {
            try {
                connectOnce()
                backoff = BASE_BACKOFF_MS
            } catch (e: Exception) {
                if (!running.get()) break
                Log.v(TAG, "SSE error: ${e.message}; retry in $backoff ms")
                try { Thread.sleep(backoff.toLong()) } catch (_: InterruptedException) { break }
                backoff = (backoff * 2).coerceAtMost(MAX_BACKOFF_MS)
            }
        }
        Log.d(TAG, "SSE loop exited.")
    }

    private fun connectOnce() {
        val dev = java.net.URLEncoder.encode(deviceId, "UTF-8")
        val url = URL(RayClipConfig.SERVER_URL.trimEnd('/') + "/v1/rooms/$roomId/events?deviceId=$dev")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = CONNECT_TIMEOUT_MS
            readTimeout = READ_TIMEOUT_MS
            setRequestProperty("Authorization", "Bearer $roomToken")
            setRequestProperty("Accept", "text/event-stream")
            setRequestProperty("Cache-Control", "no-cache")
        }
        currentConnection = conn
        try {
            check(conn.responseCode == 200) { "HTTP ${conn.responseCode}" }
            main.post { listener.onConnected() }
            BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use { reader ->
                while (running.get()) {
                    val line = reader.readLine() ?: break
                    if (line.startsWith("data: ")) handleData(line.substring(6))
                }
            }
        } finally {
            currentConnection = null
            try { conn.disconnect() } catch (_: Exception) {}
        }
    }

    private fun handleData(jsonString: String) {
        try {
            val obj = JSONObject(jsonString)
            if (obj.optBoolean("unpaired", false)) {
                main.post { listener.onUnpaired() }
                return
            }
            obj.optJSONObject("status")?.let { statusJson ->
                val status = RayClipApi.Status(
                    battery = if (statusJson.has("battery")) statusJson.optInt("battery") else null,
                    charging = statusJson.optBoolean("charging", false),
                    sourceDeviceId = statusJson.optString("sourceDeviceId", ""),
                    sourceDeviceName = statusJson.optString("sourceDeviceName", ""),
                    platform = statusJson.optString("platform", ""),
                )
                main.post { listener.onStatus(status) }
                return
            }
            val clipJson = obj.optJSONObject("clip") ?: return
            val clip = RayClipApi.Clip(
                id = clipJson.optString("id", ""),
                ciphertext = clipJson.optString("ciphertext", ""),
                sourceDeviceId = clipJson.optString("sourceDeviceId", ""),
                sourceDeviceName = clipJson.optString("sourceDeviceName", ""),
            )
            if (clip.id.isEmpty() || clip.ciphertext.isEmpty()) return
            main.post { listener.onClip(clip) }
        } catch (e: Exception) {
            Log.w(TAG, "Bad SSE payload: ${e.message}")
        }
    }

    companion object {
        private const val TAG = "RayclipSse"
        private const val BASE_BACKOFF_MS = 1000
        private const val MAX_BACKOFF_MS = 30000
        private const val CONNECT_TIMEOUT_MS = 5000
        private const val READ_TIMEOUT_MS = 60000
    }
}

package io.rayclip.android.api

import android.content.Context
import io.rayclip.android.RayClipConfig
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Typed HTTP client for the RayClip relay server.
 *
 * Pairing (pairNew/pairClaim/pairStatus) plus room-scoped clip relay. The
 * server URL is fixed (RayClipConfig); auth is the per-room bearer token.
 */
class RayClipApi(context: Context) {

    private val appContext = context.applicationContext

    // Separate threads so a clipboard upload can never queue behind a poll/fetch.
    private val uploadExecutor = Executors.newSingleThreadExecutor()
    private val fetchExecutor = Executors.newSingleThreadExecutor()
    private val pairExecutor = Executors.newSingleThreadExecutor()
    // Heartbeats run on their own thread so a frequent ping never queues behind
    // (or delays) a slow clip fetch — stale heartbeats would look like offline.
    private val pingExecutor = Executors.newSingleThreadExecutor()

    data class PairNew(val code: String, val roomId: String, val roomKey: String,
                       val roomToken: String, val expiresInSec: Int)
    data class PairClaim(val roomId: String, val roomKey: String,
                         val roomToken: String, val peerDeviceName: String)
    data class PairStatus(val status: String, val peerDeviceName: String)
    data class Clip(val id: String, val ciphertext: String,
                    val sourceDeviceId: String, val sourceDeviceName: String)

    fun interface Callback<T> {
        fun onComplete(result: Result<T>)
    }

    // ---- pairing ----

    fun pairNew(deviceName: String, cb: Callback<PairNew>) = pairExecutor.execute {
        cb.onComplete(runCatching {
            val body = JSONObject().put("deviceName", deviceName)
            // Generous timeouts: a sleeping (free-tier) relay can take 30–60s to
            // cold-start, and a 3s timeout would surface a false "internet error".
            val r = request("POST", "/v1/pair/new", body, null, connectMs = 10_000, readMs = 45_000)
            PairNew(
                r.optString("code"), r.optString("roomId"), r.optString("roomKey"),
                r.optString("roomToken"), r.optInt("expiresInSec", 120)
            )
        })
    }

    fun pairClaim(code: String, deviceName: String, cb: Callback<PairClaim>) = pairExecutor.execute {
        cb.onComplete(runCatching {
            val body = JSONObject().put("code", code).put("deviceName", deviceName)
            val r = request("POST", "/v1/pair/claim", body, null, connectMs = 10_000, readMs = 45_000)
            PairClaim(
                r.optString("roomId"), r.optString("roomKey"),
                r.optString("roomToken"), r.optString("peerDeviceName")
            )
        })
    }

    fun pairStatus(code: String, roomToken: String, cb: Callback<PairStatus>) = pairExecutor.execute {
        cb.onComplete(runCatching {
            // Long read timeout so a slow/waking relay still delivers the
            // "claimed" response instead of timing out and missing it.
            val r = request("GET", "/v1/pair/status?code=$code", null, roomToken,
                connectMs = 10_000, readMs = 20_000)
            PairStatus(r.optString("status"), r.optString("peerDeviceName"))
        })
    }

    // ---- clips ----

    /** Callback receives the number of *other* devices that were online to receive it. */
    fun postClip(
        roomId: String, roomToken: String, ciphertext: String,
        sourceDeviceId: String, sourceDeviceName: String, cb: Callback<Int>? = null,
    ) = uploadExecutor.execute {
        val result = runCatching {
            val body = JSONObject()
                .put("ciphertext", ciphertext)
                .put("sourceDeviceId", sourceDeviceId)
                .put("sourceDeviceName", sourceDeviceName)
            request("POST", "/v1/rooms/$roomId/clips", body, roomToken).optInt("deliveredTo", 0)
        }
        cb?.onComplete(result)
    }

    /** Upload an encrypted image (+ optional encrypted thumbnail). Callback receives deliveredTo. */
    fun postImage(
        roomId: String, roomToken: String, ciphertext: String, contentType: String,
        sourceDeviceId: String, sourceDeviceName: String, thumbnail: String? = null,
        cb: Callback<Int>? = null,
    ) = uploadExecutor.execute {
        val result = runCatching {
            val body = JSONObject()
                .put("ciphertext", ciphertext)
                .put("contentType", contentType)
                .put("sourceDeviceId", sourceDeviceId)
                .put("sourceDeviceName", sourceDeviceName)
            if (!thumbnail.isNullOrEmpty()) body.put("thumbnail", thumbnail)
            // Images are multi-MB — a 3s timeout trips mid-upload (the server
            // often still receives it, hence "failed but delivered"). Give it room.
            request("POST", "/v1/rooms/$roomId/image", body, roomToken,
                connectMs = 10_000, readMs = 60_000).optInt("deliveredTo", 0)
        }
        cb?.onComplete(result)
    }

    /** Report this device's battery to the room (fire-and-forget). */
    fun postStatus(
        roomId: String, roomToken: String, battery: Int, charging: Boolean,
        sourceDeviceId: String, sourceDeviceName: String,
    ) = fetchExecutor.execute {
        runCatching {
            val body = JSONObject()
                .put("battery", battery)
                .put("charging", charging)
                .put("sourceDeviceId", sourceDeviceId)
                .put("sourceDeviceName", sourceDeviceName)
            request("POST", "/v1/rooms/$roomId/status", body, roomToken)
        }
    }

    /**
     * Liveness heartbeat (fire-and-forget). The server derives peer presence
     * from these — a phone that loses Wi-Fi never closes its SSE socket, so a
     * run of missed pings is how the Mac learns this device went offline.
     */
    fun ping(roomId: String, roomToken: String, deviceId: String) = pingExecutor.execute {
        runCatching {
            val body = JSONObject().put("deviceId", deviceId)
            request("POST", "/v1/rooms/$roomId/ping", body, roomToken)
        }
    }

    /** Tell the room we're unpairing; the server notifies the peer and drops the room. */
    fun unpair(roomId: String, roomToken: String) = pairExecutor.execute {
        runCatching { request("POST", "/v1/rooms/$roomId/unpair", null, roomToken) }
    }

    fun fetchLatest(roomId: String, roomToken: String, cb: Callback<Clip?>) = fetchExecutor.execute {
        cb.onComplete(runCatching {
            val r = request("GET", "/v1/rooms/$roomId/clips/latest", null, roomToken)
            parseClip(r.optJSONObject("clip"))
        })
    }

    // ---- plumbing ----

    private fun request(
        method: String, path: String, body: JSONObject?, bearer: String?,
        connectMs: Int = 3000, readMs: Int = 3000,
    ): JSONObject {
        val url = URL(RayClipConfig.SERVER_URL.trimEnd('/') + path)
        val conn = url.openConnection() as HttpURLConnection
        try {
            conn.requestMethod = method
            conn.connectTimeout = connectMs
            conn.readTimeout = readMs
            conn.setRequestProperty("Accept", "application/json")
            if (bearer != null) conn.setRequestProperty("Authorization", "Bearer $bearer")

            if (body != null) {
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }

            val status = conn.responseCode
            val stream = if (status >= 400) conn.errorStream else conn.inputStream
            val raw = BufferedReader(InputStreamReader(stream, Charsets.UTF_8)).use { it.readText() }
            check(status in 200..299) { "HTTP $status: $raw" }
            return if (raw.isBlank()) JSONObject() else JSONObject(raw)
        } finally {
            conn.disconnect()
        }
    }

    private fun parseClip(obj: JSONObject?): Clip? {
        if (obj == null) return null
        val id = obj.optString("id", "")
        val ciphertext = obj.optString("ciphertext", "")
        if (id.isEmpty() || ciphertext.isEmpty()) return null
        return Clip(id, ciphertext, obj.optString("sourceDeviceId", ""), obj.optString("sourceDeviceName", ""))
    }
}

package com.rayclip.app

import android.content.Context
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.HandlerThread
import android.provider.MediaStore
import android.util.Log
import com.rayclip.app.api.RayClipApi
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.Pairing
import com.rayclip.app.settings.RayClipSettings
import com.rayclip.app.util.RayClipCrypto

/**
 * Watches MediaStore for new screenshots and syncs them according to the user's mode.
 *
 * AUTO    -> read, try paired LAN delivery, fall back to encrypted relay.
 * ONE_TAP -> post a notification with a "Send" action; send only on tap.
 * OFF     -> not registered.
 *
 * Android cannot provide this through the Photo Picker or Sharesheet because the whole
 * point is to notice screenshots automatically after the user opts in.
 */
class ScreenshotWatcher(
    private val context: Context,
    private val localFiles: LocalFileTransfer? = null,
) {

    private val api = RayClipApi(context)
    private var thread: HandlerThread? = null
    private var observer: ContentObserver? = null

    fun start() {
        if (observer != null) return
        val ht = HandlerThread("rayclip-screenshots").apply { start() }
        thread = ht
        val handler = Handler(ht.looper)
        val obs = object : ContentObserver(handler) {
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                handler.post { scanForNewScreenshot() }
            }
        }
        context.contentResolver.registerContentObserver(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true, obs
        )
        observer = obs
        Handler(ht.looper).post { baselineIfNeeded() }
        Log.d(TAG, "Screenshot watcher started.")
    }

    fun stop() {
        observer?.let { context.contentResolver.unregisterContentObserver(it) }
        observer = null
        thread?.quitSafely()
        thread = null
    }

    /** Record the newest screenshot id without sending, so first-run doesn't dump history. */
    private fun baselineIfNeeded() {
        if (RayClipSettings.getLastScreenshotId(context) != 0L) return
        queryLatestScreenshot()?.let { RayClipSettings.setLastScreenshotId(context, it.id) }
    }

    private fun scanForNewScreenshot() {
        val mode = RayClipSettings.getScreenshotMode(context)
        if (mode == RayClipSettings.SCREENSHOT_OFF) return
        if (!PairStore.isPaired(context)) return

        val shot = queryLatestScreenshot() ?: return
        if (shot.id <= RayClipSettings.getLastScreenshotId(context)) return
        RayClipSettings.setLastScreenshotId(context, shot.id)

        when (mode) {
            RayClipSettings.SCREENSHOT_AUTO -> sendScreenshot(shot.uri)
            RayClipSettings.SCREENSHOT_ONE_TAP -> ScreenshotNotifier.prompt(context, shot.uri)
        }
    }

    /** Public so the one-tap notification action can trigger the actual send. */
    fun sendScreenshot(uri: Uri) {
        val pairing = PairStore.load(context) ?: return
        val mode = RayClipSettings.getScreenshotMode(context)
        val contentType = context.contentResolver.getType(uri) ?: "image/png"
        Analytics.track(
            Analytics.Event.SCREENSHOT_SEND_ATTEMPTED,
            mapOf("mode" to mode, "content_type" to contentType),
        )
        val bytes = try {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        } catch (e: Exception) {
            Log.w(TAG, "Read screenshot failed: ${e.message}")
            null
        } ?: run {
            trackScreenshotResult(mode, "failed", reason = "read_failed")
            return
        }

        if (bytes.size > MAX_IMAGE_BYTES) {
            Log.w(TAG, "Screenshot too large (${bytes.size} bytes); skipping.")
            trackScreenshotResult(mode, "failed", reason = "too_large")
            ScreenshotNotifier.result(context, R.string.shot_result_too_large)
            return
        }

        val name = displayName(uri).ifBlank { "Rayclip Screenshot.png" }
        val localTransfer = localFiles
        if (localTransfer != null) {
            localTransfer.sendScreenshot(bytes, name, contentType) { deliveredLocally ->
                if (deliveredLocally) {
                    trackScreenshotResult(mode, "delivered", deliveryPath = "lan")
                    ScreenshotNotifier.result(context, R.string.shot_result_sent)
                } else {
                    postScreenshotViaServer(bytes, contentType, pairing, mode)
                }
            }
        } else {
            postScreenshotViaServer(bytes, contentType, pairing, mode)
        }
    }

    private fun postScreenshotViaServer(
        bytes: ByteArray,
        contentType: String,
        pairing: Pairing,
        mode: String,
    ) {
        val ciphertext = RayClipCrypto.encryptBytes(bytes, pairing.roomKey)
        if (ciphertext == null) {
            trackScreenshotResult(mode, "failed", reason = "encryption")
            ScreenshotNotifier.result(context, R.string.shot_result_failed)
            return
        }
        val thumbnail = makeThumbnail(bytes)?.let { RayClipCrypto.encryptBytes(it, pairing.roomKey) }
        api.postImage(
            roomId = pairing.roomId,
            roomToken = pairing.roomToken,
            ciphertext = ciphertext,
            contentType = contentType,
            sourceDeviceId = RayClipSettings.getDeviceId(context),
            sourceDeviceName = RayClipSettings.getDeviceName(context),
            thumbnail = thumbnail,
        ) { result ->
            val msg = result.fold(
                onSuccess = { delivered ->
                    if (delivered > 0) {
                        trackScreenshotResult(mode, "delivered", deliveryPath = "relay")
                        R.string.shot_result_sent
                    } else {
                        trackScreenshotResult(mode, "saved_offline", deliveryPath = "relay")
                        R.string.shot_result_offline
                    }
                },
                onFailure = {
                    trackScreenshotResult(mode, "failed", deliveryPath = "relay", reason = "network")
                    R.string.shot_result_failed
                },
            )
            ScreenshotNotifier.result(context, msg)
        }
    }

    private fun trackScreenshotResult(
        mode: String,
        result: String,
        deliveryPath: String? = null,
        reason: String? = null,
    ) {
        val properties = mutableMapOf<String, Any>(
            "mode" to mode,
            "result" to result,
        )
        deliveryPath?.let { properties["delivery_path"] = it }
        reason?.let { properties["reason"] = it }
        Analytics.track(Analytics.Event.SCREENSHOT_SEND_RESULT, properties)
    }

    private fun displayName(uri: Uri): String = try {
        context.contentResolver.query(
            uri,
            arrayOf(MediaStore.Images.Media.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { c ->
            if (c.moveToFirst()) c.getString(0).orEmpty() else ""
        }.orEmpty()
    } catch (_: Exception) {
        ""
    }

    /** Downscale to a small JPEG for the Mac notch preview. */
    private fun makeThumbnail(bytes: ByteArray): ByteArray? = try {
        val full = android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        if (full == null) {
            null
        } else {
            val maxDim = 240
            val scale = minOf(maxDim.toFloat() / full.width, maxDim.toFloat() / full.height, 1f)
            val w = (full.width * scale).toInt().coerceAtLeast(1)
            val h = (full.height * scale).toInt().coerceAtLeast(1)
            val scaled = android.graphics.Bitmap.createScaledBitmap(full, w, h, true)
            val out = java.io.ByteArrayOutputStream()
            scaled.compress(android.graphics.Bitmap.CompressFormat.JPEG, 55, out)
            if (scaled !== full) scaled.recycle()
            full.recycle()
            out.toByteArray()
        }
    } catch (e: Exception) {
        Log.w(TAG, "Thumbnail failed: ${e.message}")
        null
    }

    private fun queryLatestScreenshot(): Screenshot? {
        val collection = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.RELATIVE_PATH,
            MediaStore.Images.Media.DATA,
            MediaStore.Images.Media.DISPLAY_NAME,
        )
        return try {
            context.contentResolver.query(
                collection,
                projection,
                null,
                null,
                "${MediaStore.Images.Media._ID} DESC",
            )?.use { c ->
                val idCol = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                val pathCol = c.getColumnIndex(MediaStore.Images.Media.RELATIVE_PATH)
                val dataCol = c.getColumnIndex(MediaStore.Images.Media.DATA)
                val nameCol = c.getColumnIndex(MediaStore.Images.Media.DISPLAY_NAME)
                while (c.moveToNext()) {
                    val id = c.getLong(idCol)
                    val path = if (pathCol >= 0) c.getString(pathCol).orEmpty() else ""
                    val data = if (dataCol >= 0) c.getString(dataCol).orEmpty() else ""
                    val name = if (nameCol >= 0) c.getString(nameCol).orEmpty() else ""
                    if (looksLikeScreenshot(path, data, name)) {
                        return@use Screenshot(id, Uri.withAppendedPath(collection, id.toString()))
                    }
                }
                null
            }
        } catch (e: Exception) {
            Log.w(TAG, "Query screenshots failed: ${e.message}")
            null
        }
    }

    private fun looksLikeScreenshot(relativePath: String, data: String, name: String): Boolean {
        val rel = relativePath.lowercase()
        val dataPath = data.lowercase()
        val fileName = name.lowercase()
        val hay = "$rel $dataPath $fileName"

        if (hay.contains("rayclip")) return false

        val hasScreenshotToken =
            fileName.contains("screenshot") ||
                fileName.contains("screen_shot") ||
                fileName.contains("screen-shot") ||
                rel.contains("screenshot") ||
                dataPath.contains("/screenshots/")

        return hasScreenshotToken
    }

    data class Screenshot(val id: Long, val uri: Uri)

    companion object {
        private const val TAG = "RayclipShot"
        private const val MAX_IMAGE_BYTES = 5 * 1024 * 1024
    }
}

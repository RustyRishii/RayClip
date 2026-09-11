package com.rayclip.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.rayclip.app.api.RayClipApi
import com.rayclip.app.settings.Pairing
import com.rayclip.app.settings.RayClipSettings
import com.rayclip.app.util.RayClipCrypto
import java.util.concurrent.atomic.AtomicBoolean

object ClipboardTextSender {
    enum class Result {
        DELIVERED,
        SAVED_OFFLINE,
        FAILED,
    }

    private const val SERVER_FALLBACK_DELAY_MS = 120L
    private const val SERVER_OFFLINE_GRACE_MS = 2_500L

    fun send(
        context: Context,
        text: String,
        pairing: Pairing,
        source: String = "unknown",
        callback: (Result) -> Unit,
    ) {
        val app = context.applicationContext
        val main = Handler(Looper.getMainLooper())
        val completed = AtomicBoolean(false)
        var localFailed = false
        var serverStarted = false
        var serverFailed = false
        var serverOffline = false

        Analytics.track(
            Analytics.Event.CLIP_SEND_ATTEMPTED,
            mapOf("content_type" to "text", "source" to source),
        )

        fun finish(result: Result) {
            if (completed.compareAndSet(false, true)) {
                Analytics.track(
                    Analytics.Event.CLIP_SEND_RESULT,
                    mapOf(
                        "content_type" to "text",
                        "source" to source,
                        "result" to result.name.lowercase(),
                    ),
                )
                main.post { callback(result) }
            }
        }

        fun startServerFallback() {
            if (serverStarted || completed.get()) return
            serverStarted = true
            val ciphertext = RayClipCrypto.encrypt(text, pairing.roomKey)
            if (ciphertext == null) {
                serverFailed = true
                if (localFailed) finish(Result.FAILED)
                return
            }
            RayClipApi(app).postClip(
                roomId = pairing.roomId,
                roomToken = pairing.roomToken,
                ciphertext = ciphertext,
                sourceDeviceId = RayClipSettings.getDeviceId(app),
                sourceDeviceName = RayClipSettings.getDeviceName(app),
            ) { result ->
                main.post {
                    result.fold(
                        onSuccess = { delivered ->
                            if (delivered > 0) {
                                finish(Result.DELIVERED)
                            } else {
                                serverOffline = true
                                if (localFailed) {
                                    finish(Result.SAVED_OFFLINE)
                                } else {
                                    main.postDelayed({
                                        if (!completed.get()) finish(Result.SAVED_OFFLINE)
                                    }, SERVER_OFFLINE_GRACE_MS)
                                }
                            }
                        },
                        onFailure = {
                            serverFailed = true
                            if (localFailed) finish(Result.FAILED)
                        },
                    )
                }
            }
        }

        LocalFileTransfer(app).sendClipboard(text) { deliveredLocally ->
            main.post {
                if (deliveredLocally) {
                    finish(Result.DELIVERED)
                } else {
                    localFailed = true
                    when {
                        !serverStarted -> startServerFallback()
                        serverOffline -> finish(Result.SAVED_OFFLINE)
                        serverFailed -> finish(Result.FAILED)
                    }
                }
            }
        }

        main.postDelayed({
            if (!completed.get()) startServerFallback()
        }, SERVER_FALLBACK_DELAY_MS)
    }
}

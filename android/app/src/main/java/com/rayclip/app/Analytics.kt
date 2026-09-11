package com.rayclip.app

import android.content.Context
import android.os.Build
import com.posthog.PersonProfiles
import com.posthog.PostHog
import com.posthog.android.PostHogAndroid
import com.posthog.android.PostHogAndroidConfig
import com.rayclip.app.settings.RayClipSettings

/**
 * Privacy-safe analytics boundary for the Android app.
 *
 * Analytics is always on when configured. Keep event properties coarse and never add clipboard
 * contents, file names, screenshot bytes, pairing credentials, or raw errors.
 */
object Analytics {
    object Event {
        const val APP_OPENED = "app_opened"
        const val ONBOARDING_STARTED = "onboarding_started"
        const val ONBOARDING_COMPLETED = "onboarding_completed"
        const val ONBOARDING_SKIPPED = "onboarding_skipped"
        const val PAIRING_STARTED = "pairing_started"
        const val PAIRING_COMPLETED = "pairing_completed"
        const val PAIRING_FAILED = "pairing_failed"
        const val PAIRING_REMOVED = "pairing_removed"
        const val SYNC_CONNECTED = "sync_connected"
        const val CLIP_SEND_ATTEMPTED = "clip_send_attempted"
        const val CLIP_SEND_RESULT = "clip_send_result"
        const val CLIP_RECEIVED = "clip_received"
        const val FILE_TRANSFER_ATTEMPTED = "file_transfer_attempted"
        const val FILE_TRANSFER_RESULT = "file_transfer_result"
        const val SCREENSHOT_SEND_ATTEMPTED = "screenshot_send_attempted"
        const val SCREENSHOT_SEND_RESULT = "screenshot_send_result"
        const val SETTING_CHANGED = "setting_changed"
    }

    private const val PLATFORM = "android"
    private var initialized = false
    private lateinit var appContext: Context

    fun initialize(context: Context) {
        if (initialized) return
        appContext = context.applicationContext
        val token = BuildConfig.POSTHOG_PROJECT_TOKEN.trim()
        if (token.isEmpty()) return

        val config = PostHogAndroidConfig(
            apiKey = token,
            host = BuildConfig.POSTHOG_HOST.trim().ifEmpty { "https://us.i.posthog.com" },
        ).apply {
            captureApplicationLifecycleEvents = false
            captureScreenViews = false
            captureDeepLinks = false
            sessionReplay = true
            sessionReplayConfig.maskAllTextInputs = true
            sessionReplayConfig.maskAllImages = true
            sessionReplayConfig.captureLogcat = false
            sessionReplayConfig.screenshot = false
            errorTrackingConfig.autoCapture = false
            personProfiles = PersonProfiles.IDENTIFIED_ONLY
            setDefaultPersonProperties = false
            sendFeatureFlagEvent = false
            optOut = false
            debug = BuildConfig.DEBUG
        }

        runCatching {
            PostHogAndroid.setup(appContext, config)
            initialized = true
            identifyUser()
            track(Event.APP_OPENED)
        }
    }

    private fun identifyUser() {
        PostHog.identify(
            distinctId = RayClipSettings.getDeviceId(appContext),
            userProperties = mapOf(
                "platform" to PLATFORM,
                "app_version" to BuildConfig.VERSION_NAME,
                "app_build" to BuildConfig.VERSION_CODE,
                "os_version" to Build.VERSION.RELEASE.orEmpty(),
                "os_api_level" to Build.VERSION.SDK_INT,
                "device_manufacturer" to Build.MANUFACTURER.orEmpty(),
                "device_model" to Build.MODEL.orEmpty(),
            ),
        )
    }

    fun track(event: String, properties: Map<String, Any> = emptyMap()) {
        if (!initialized) return
        PostHog.capture(
            event = event,
            properties = buildMap {
                put("platform", PLATFORM)
                putAll(properties)
            },
        )
    }

    fun bucketCount(count: Int): String = when {
        count <= 1 -> "1"
        count <= 5 -> "2_5"
        count <= 10 -> "6_10"
        else -> "11_plus"
    }
}

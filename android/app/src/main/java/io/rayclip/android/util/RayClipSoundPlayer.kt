package io.rayclip.android.util

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.util.Log
import io.rayclip.android.R
import io.rayclip.android.settings.RayClipSettings

object RayClipSoundPlayer {
    private const val TAG = "RayclipSound"

    fun notificationUri(context: Context): Uri =
        Uri.parse("android.resource://${context.packageName}/${R.raw.dragon_studio_notification_click_sound_455421}")

    fun notificationAttributes(): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

    fun play(context: Context, force: Boolean = false) {
        val app = context.applicationContext
        if (!force && !RayClipSettings.isSoundEnabled(app)) return

        runCatching {
            val player = MediaPlayer.create(
                app,
                R.raw.dragon_studio_notification_click_sound_455421,
                notificationAttributes(),
                0
            )
                ?: return
            player.setVolume(0.92f, 0.92f)
            player.setOnCompletionListener { it.release() }
            player.setOnErrorListener { mp, _, _ ->
                mp.release()
                true
            }
            player.start()
        }.onFailure {
            Log.w(TAG, "Sound playback failed: ${it.message}")
        }
    }
}

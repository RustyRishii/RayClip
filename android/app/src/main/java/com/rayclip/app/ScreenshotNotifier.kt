package com.rayclip.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.rayclip.app.remoteui.tinted
import com.rayclip.app.remoteui.uiText

/**
 * Notifications for the screenshot-sync flow:
 *  - prompt(): one-tap mode — "New screenshot — send to your Mac?" with a Send action.
 *  - result(): brief confirmation after a send (both modes).
 */
object ScreenshotNotifier {

    private const val CHANNEL_ID = "rayclip_screenshots_heads_up_v1"
    private const val PROMPT_ID = 4243
    private const val RESULT_ID = 4244

    fun prompt(context: Context, uri: Uri) {
        ensureChannel(context)
        val send = PendingIntent.getForegroundService(
            context, uri.hashCode(),
            Intent(context, ClipboardSyncService::class.java)
                .setAction(ClipboardSyncService.ACTION_SEND_SCREENSHOT)
                .setData(uri),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val n = baseBuilder(context)
            .setContentTitle(context.uiText(R.string.shot_prompt_title))
            .setContentText(context.uiText(R.string.shot_prompt_body))
            .setCategory(Notification.CATEGORY_STATUS)
            .setPriority(Notification.PRIORITY_HIGH)
            .setDefaults(Notification.DEFAULT_ALL)
            .setAutoCancel(true)
            .addAction(
                Notification.Action.Builder(
                    null, context.uiText(R.string.shot_action_send), send
                ).build()
            )
            .build()
        nm(context).notify(PROMPT_ID, n)
    }

    fun result(context: Context, messageRes: Int) {
        ensureChannel(context)
        nm(context).cancel(PROMPT_ID)
        val n = baseBuilder(context)
            .setContentTitle(context.uiText(R.string.app_name))
            .setContentText(context.uiText(messageRes))
            .setCategory(Notification.CATEGORY_STATUS)
            .setPriority(Notification.PRIORITY_HIGH)
            .setDefaults(Notification.DEFAULT_ALL)
            .setAutoCancel(true)
            .setTimeoutAfter(4000)
            .build()
        nm(context).notify(RESULT_ID, n)
    }

    private fun baseBuilder(context: Context): Notification.Builder =
        Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_rayclip)
            .tinted()

    private fun nm(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    private fun ensureChannel(context: Context) {
        val nm = nm(context)
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    context.uiText(R.string.shot_channel),
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Screenshot sync prompts"
                    enableVibration(true)
                }
            )
        }
    }
}

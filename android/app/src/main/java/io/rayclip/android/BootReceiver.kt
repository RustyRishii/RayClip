package io.rayclip.android

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import io.rayclip.android.settings.PairStore
import io.rayclip.android.settings.RayClipSettings

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_LOCKED_BOOT_COMPLETED) return
        BatteryWidgetProvider.updateAll(context)
        if (!PairStore.isPaired(context)) return
        if (!RayClipSettings.isSyncEnabled(context)) return
        ClipboardSyncService.start(context)
    }
}

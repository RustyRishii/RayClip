package com.rayclip.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.RayClipSettings

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_LOCKED_BOOT_COMPLETED) return
        if (!PairStore.isPaired(context)) return
        if (!RayClipSettings.isSyncEnabled(context)) return
        ClipboardSyncService.start(context)
    }
}

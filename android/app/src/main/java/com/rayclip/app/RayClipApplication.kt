package com.rayclip.app

import android.app.Application
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.UiMemory

class RayClipApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Analytics.initialize(this)
        RemoteUi.init(this)
        UiMemory.init(this)
    }
}

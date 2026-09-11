package com.rayclip.app

import android.app.Application

class RayClipApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Analytics.initialize(this)
    }
}

package com.totclash.app

import android.app.Application
import android.content.Context
import com.totclash.app.common.GlobalState

class TotClashApplication : Application() {
    override fun attachBaseContext(base: Context?) {
        super.attachBaseContext(base)
        GlobalState.init(this)
    }

    override fun onCreate() {
        super.onCreate()
        UsageCollector.launch()
    }
}

package com.bearmoni.afina

import android.app.Application
import com.bearmoni.afina.di.DefaultAppComponent
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.bearmoni.afina.di.LaunchArgs

/**
 * Process entry point: builds the container once and starts the demo seeding
 * when the debug launch extras ask for it.
 */
class AfinaApplication : Application() {

    lateinit var component: DefaultAppComponent
        private set

    override fun onCreate() {
        super.onCreate()
        // PDFBox ships its glyph tables as assets; without them a statement in
        // Cyrillic is read as a page of garbage, so this has to come before any
        // parsing happens
        PDFBoxResourceLoader.init(this)
        component = DefaultAppComponent(this)
        LaunchArgs.set(readLaunchArgs())
        component.seedDemoDataIfNeeded()
    }

    /**
     * Debug flags can be passed as `-flag` arguments (adb am start ... --es ...);
     * they mirror the iOS launch arguments so both apps can be driven equally.
     */
    private fun readLaunchArgs(): List<String> {
        if (!BuildConfig.DEBUG) return emptyList()
        val flags = mutableListOf<String>()
        // the flags mirror the iOS launch arguments; enable them per device
        // through the debug preferences (adb shell + SharedPreferences editor)
        val prefs = getSharedPreferences("afina.debug", MODE_PRIVATE)
        if (prefs.getBoolean("afina-demo-data", false)) flags += "-afina-demo-data"
        if (prefs.getBoolean("afina-selftest", false)) flags += "-afina-selftest"
        if (prefs.getBoolean("afina-syncprobe", false)) flags += "-afina-syncprobe"
        return flags
    }

    /**
     * Stores one debug flag for the next start, e.g.
     * `adb shell am broadcast -a com.bearmoni.Afina.DEBUG --es flag afina-demo-data`.
     */
    fun enableDebugFlag(flag: String) {
        getSharedPreferences("afina.debug", MODE_PRIVATE).edit().putBoolean(flag, true).apply()
    }
}

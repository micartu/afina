package com.bearmoni.afina.data.local

import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import java.util.Locale

/**
 * The interface language chosen in the Statistics tab.
 *
 * The app follows the system language by default; a pick overrides it for the
 * whole activity. The override is applied in `Activity.attachBaseContext`, so the
 * resources of every screen resolve against the picked locale, and the pick is
 * persisted next to the other preferences. Recreating the activity -- what the
 * picker does -- is what makes the change visible.
 *
 * Mirrors `LanguagePreferences` in `Afina/Services/LanguagePreferences.swift`.
 */
class LanguagePreferences(private val prefs: SharedPreferences) {

    /** the picked tag; `null` means "follow the system" */
    var languageTag: String?
        get() = prefs.getString(KEY_LANGUAGE, null)?.takeIf { it.isNotBlank() }
        set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove(KEY_LANGUAGE) else putString(KEY_LANGUAGE, value)
            }.apply()
        }

    /**
     * The `base` context with the picked locale, or `base` itself when the app
     * follows the system. Called from `attachBaseContext`, before any view exists.
     */
    fun wrap(base: Context): Context {
        val tag = languageTag ?: return base
        val locale = Locale.forLanguageTag(tag)
        Locale.setDefault(locale)
        val configuration = Configuration(base.resources.configuration)
        configuration.setLocale(locale)
        configuration.setLayoutDirection(locale)
        return base.createConfigurationContext(configuration)
    }

    companion object {
        private const val KEY_LANGUAGE = "afina.interface.language"

        /** the picker values, `null` first so "system" is the default row */
        val OPTIONS: List<String?> = listOf(null, "en", "ru")
    }
}
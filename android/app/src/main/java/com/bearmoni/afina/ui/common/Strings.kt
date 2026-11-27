package com.bearmoni.afina.ui.common

import android.content.Context
import com.bearmoni.afina.R

/**
 * Resolves the user facing texts of a store.
 *
 * The stores own the alerts (they mirror the SwiftUI coordinators), so they need
 * the translations too, while a `ViewModel` has no `Context` of its own. Each
 * screen therefore hands its store a resolver: `Context::getString` in the app,
 * a lambda in the tests — the counterpart of `L10n.t` in the Swift target.
 */
fun interface Strings {
    fun get(resId: Int, vararg args: Any): String

    companion object {
        /** the resolver of a [Context], using the locale of the current configuration */
        fun of(context: Context): Strings = Strings { resId, args -> context.getString(resId, *args) }

        /** English texts for the unit tests that run without Android resources */
        fun forTests(): Strings = Strings { resId, _ -> TEST_STRINGS[resId] ?: "res:$resId" }
    }
}

private val TEST_STRINGS: Map<Int, String> = mapOf(
    R.string.common_ok to "OK",
    R.string.common_cancel to "Cancel",
    R.string.statistics_sign_out to "Sign out",
    R.string.statistics_sign_out_confirm_title to "Sign out?",
    R.string.statistics_sign_out_confirm_message to
        "The cached data stays on the device; you will need the password the next time.",
    R.string.statistics_sync_failed to "Sync failed",
    R.string.statistics_sync_error_offline to
        "The API service is not reachable. Your changes stay on the device.",
    R.string.statistics_sync_error_running to "A sync is already running.",
    R.string.statistics_sync_error_failed to "The sync failed."
)

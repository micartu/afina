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
    fun get(
        resId: Int,
        vararg args: Any,
    ): String

    companion object {
        /** the resolver of a [Context], using the locale of the current configuration */
        fun of(context: Context): Strings = Strings { resId, args -> context.getString(resId, *args) }

        /** English texts for the unit tests that run without Android resources */
        fun forTests(): Strings = Strings { resId, _ -> TEST_STRINGS[resId] ?: "res:$resId" }
    }
}

private val TEST_STRINGS: Map<Int, String> =
    mapOf(
        R.string.common_ok to "OK",
        R.string.common_cancel to "Cancel",
        R.string.settings_sign_out to "Sign out",
        R.string.settings_sign_out_confirm_title to "Sign out?",
        R.string.settings_sign_out_confirm_message to
            "The cached data stays on the device; you will need the password the next time.",
        R.string.settings_sync_failed to "Sync failed",
        R.string.settings_sync_error_offline to
            "The API service is not reachable. Your changes stay on the device.",
        R.string.settings_sync_error_running to "A sync is already running.",
        R.string.settings_sync_error_failed to "The sync failed.",
        R.string.import_failed_title to "The statement could not be read",
        R.string.import_error_no_account to "Add an account before importing a statement.",
        R.string.import_error_no_operations to "The statement has no operations.",
        R.string.import_error_unreadable to "The file is not a statement this app can read.",
        R.string.reports_no_category to "No category",
        R.string.reports_no_user to "No user",
        R.string.reports_no_account to "No account",
        R.string.reports_unknown_category to "Unknown category",
        R.string.reports_unknown_user to "Unknown user",
        R.string.reports_unknown_account to "Unknown account",
    )
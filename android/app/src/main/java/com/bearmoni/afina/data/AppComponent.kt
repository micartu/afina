package com.bearmoni.afina.data

import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.local.LanguagePreferences
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.remote.FinanceApiService
import com.bearmoni.afina.data.remote.HttpTransport
import com.bearmoni.afina.data.repository.DataPurgeService
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncService

/**
 * The root container, the counterpart of `AppComponent` (`Needle` based on iOS).
 *
 * Everything is a lazy `by lazy` singleton, so the objects live exactly as long
 * as the application process does -- the same `shared { }` semantics the
 * Needle component has.
 */
interface AppComponent {
    /** the user's preference from the Settings tab ("sync with the cloud") */
    val syncPreferences: SyncPreferences

    /** the interface language picked in the Settings tab */
    val languagePreferences: LanguagePreferences

    /** One transport per process, so a deferred re-login shares the connection pool. */
    val transport: HttpTransport

    val authService: AuthService
    val financeApiService: FinanceApiService
    val financeCache: FinanceCache
    val syncService: SyncService

    /** deletes the records of the signed in user from the device or everywhere */
    val dataPurgeService: DataPurgeService
}
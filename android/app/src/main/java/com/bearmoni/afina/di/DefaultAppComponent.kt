package com.bearmoni.afina.di

import android.content.Context
import androidx.room.Room
import com.bearmoni.afina.data.AppComponent
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.local.AfinaDatabase
import com.bearmoni.afina.data.local.DefaultAuthTokenStore
import com.bearmoni.afina.data.local.LanguagePreferences
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.remote.ApiServiceConfiguration
import com.bearmoni.afina.data.remote.FinanceApiService
import com.bearmoni.afina.data.remote.HttpTransport
import com.bearmoni.afina.data.repository.DataPurgeService
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Application wide container. Registration order does not matter because every
 * member is lazy; the very first access builds the graph, like
 * `DependencyInjection.boot()` does on iOS.
 */
class DefaultAppComponent(
    context: Context,
    val configuration: ApiServiceConfiguration = ApiServiceConfiguration.fromBuild(),
) : AppComponent {
    private val appContext = context.applicationContext
    private val backgroundScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    /** all preferences share one file, exactly like the iOS `KeyValueStorage` suite */
    val preferences = appContext.getSharedPreferences("afina", Context.MODE_PRIVATE)

    private val tokenStore by lazy { DefaultAuthTokenStore(preferences) }

    override val syncPreferences by lazy { SyncPreferences(preferences) }

    override val languagePreferences by lazy { LanguagePreferences(preferences) }

    override val transport: HttpTransport by lazy { HttpTransport() }

    val database: AfinaDatabase by lazy {
        Room
            .databaseBuilder(appContext, AfinaDatabase::class.java, "afina.db")
            // the cache is a mirror of the API service: dropping it on a schema
            // change only costs a resync, never user data
            .fallbackToDestructiveMigration(dropAllTables = true)
            .build()
    }

    override val authService: AuthService by lazy {
        AuthService(
            config = configuration,
            store = tokenStore,
            transport = transport,
        )
    }

    override val financeApiService: FinanceApiService by lazy {
        FinanceApiService(configuration, authService, transport)
    }

    override val financeCache: FinanceCache by lazy {
        FinanceCache(database.financeDao())
    }

    override val syncService: SyncService by lazy {
        SyncService(cache = financeCache, remote = financeApiService)
    }

    override val dataPurgeService: DataPurgeService by lazy {
        DataPurgeService(cache = financeCache, remote = financeApiService)
    }

    /** the demo data is written off the main thread at start up */
    fun seedDemoDataIfNeeded() {
        if (!DebugSeeder.isEnabled && !DebugSeeder.isSelfTest) return
        backgroundScope.launch {
            DebugSeeder.seedIfNeeded(financeCache)
            if (DebugSeeder.isSelfTest) {
                DebugSeeder.runSelfTest(financeCache)
            }
        }
    }
}
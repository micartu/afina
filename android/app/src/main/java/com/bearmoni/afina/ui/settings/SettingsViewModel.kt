package com.bearmoni.afina.ui.settings

import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.repository.DataPurgeService
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncService
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import java.io.File

class SettingsViewModel(
    sync: SyncService,
    preferences: SyncPreferences,
    auth: AuthService,
    cache: FinanceCache,
    purge: DataPurgeService,
    strings: Strings,
    openFile: suspend (String) -> File,
) : MviViewModel<SettingsState, SettingsAction, SettingsEffect, SettingsStore>(
        SettingsStore(
            sync = sync,
            preferences = preferences,
            auth = auth,
            cache = cache,
            purge = purge,
            strings = strings,
            openFile = openFile,
            scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
        ),
    ) {
    companion object {
        fun factory(
            sync: SyncService,
            preferences: SyncPreferences,
            auth: AuthService,
            cache: FinanceCache,
            purge: DataPurgeService,
            strings: Strings,
            openFile: suspend (String) -> File,
        ): ViewModelProvider.Factory =
            MviViewModel.factory {
                SettingsViewModel(sync, preferences, auth, cache, purge, strings, openFile)
            }
    }
}
package com.bearmoni.afina.ui.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.repository.SyncService
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class SettingsViewModel(
    sync: SyncService,
    preferences: SyncPreferences,
    auth: AuthService,
    strings: Strings
) : MviViewModel<SettingsState, SettingsAction, SettingsEffect, SettingsStore>(
    SettingsStore(
        sync = sync,
        preferences = preferences,
        auth = auth,
        strings = strings,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    )
) {
    companion object {
        fun factory(
            sync: SyncService,
            preferences: SyncPreferences,
            auth: AuthService,
            strings: Strings
        ): ViewModelProvider.Factory = MviViewModel.factory {
            SettingsViewModel(sync, preferences, auth, strings)
        }
    }
}
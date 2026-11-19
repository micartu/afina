package com.bearmoni.afina.ui.statistics

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class StatisticsViewModel(
    cache: FinanceCache,
    sync: SyncService,
    preferences: SyncPreferences
) : MviViewModel<StatisticsState, StatisticsAction, StatisticsEffect, StatisticsStore>(
    StatisticsStore(
        cache = cache,
        sync = sync,
        preferences = preferences,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    )
) {
    companion object {
        fun factory(
            cache: FinanceCache,
            sync: SyncService,
            preferences: SyncPreferences
        ): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T =
                StatisticsViewModel(cache, sync, preferences) as T
        }
    }
}

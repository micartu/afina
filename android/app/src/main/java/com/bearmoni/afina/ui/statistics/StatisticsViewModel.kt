package com.bearmoni.afina.ui.statistics

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class StatisticsViewModel(
    cache: FinanceCache
) : MviViewModel<StatisticsState, StatisticsAction, StatisticsEffect, StatisticsStore>(
    StatisticsStore(
        cache = cache,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    )
) {
    companion object {
        fun factory(cache: FinanceCache): ViewModelProvider.Factory =
            MviViewModel.factory { StatisticsViewModel(cache) }
    }
}
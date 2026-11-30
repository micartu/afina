package com.bearmoni.afina.ui.statistics

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.CoroutineScope

/**
 * Port of `StatisticsViewStore`.
 *
 * The screen reports what the cache holds: the sync switch, the interface
 * language, the signed in user and the sign-out all moved to
 * [com.bearmoni.afina.ui.settings.SettingsStore].
 */
class StatisticsStore(
    private val cache: FinanceCache,
    scope: CoroutineScope
) : MviStore<StatisticsState, StatisticsAction, StatisticsEffect>(StatisticsState(), scope) {

    override suspend fun reduce(action: StatisticsAction) {
        when (action) {
            StatisticsAction.Appeared, StatisticsAction.Reload -> reload()
            StatisticsAction.OpenReports -> emit(StatisticsEffect.OpenReports)
        }
    }

    private suspend fun reload() {
        val statistics = cache.statistics()
        setState { it.copy(statistics = statistics, isLoading = false) }
    }
}
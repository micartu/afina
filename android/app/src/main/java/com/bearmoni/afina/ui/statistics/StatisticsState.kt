package com.bearmoni.afina.ui.statistics

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.repository.CacheStatistics

/** Port of `StatisticsViewState`. */
data class StatisticsState(
    val isLoading: Boolean = true,
    val statistics: CacheStatistics = CacheStatistics()
) : MviState

/** Port of `StatisticsViewAction`. */
sealed interface StatisticsAction : MviAction {
    data object Appeared : StatisticsAction
    data object Reload : StatisticsAction

    /** opens the reports screen (`StatisticsCoordinatorRoute.reports`) */
    data object OpenReports : StatisticsAction
}

/**
 * Port of the navigation of `StatisticsCoordinator`: the tab reports what the
 * cache holds and opens the grouped reports. The controls that used to live
 * here are in [com.bearmoni.afina.ui.settings.SettingsScreen] now.
 */
sealed interface StatisticsEffect : MviEffect {
    /** the user tapped the reports row: `StatisticsCoordinatorRoute.reports` */
    data object OpenReports : StatisticsEffect
}
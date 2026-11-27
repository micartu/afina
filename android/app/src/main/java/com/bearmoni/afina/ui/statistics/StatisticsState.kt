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
}

/**
 * Port of `StatisticsViewAction`. The screen reports only; the controls that
 * used to live here (sync, language, the signed in user and the sign-out) are
 * in [com.bearmoni.afina.ui.settings.SettingsScreen] now, so there is nothing
 * left to emit.
 */
sealed interface StatisticsEffect : MviEffect
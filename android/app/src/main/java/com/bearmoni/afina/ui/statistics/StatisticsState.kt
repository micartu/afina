package com.bearmoni.afina.ui.statistics

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.repository.CacheStatistics

/** Port of `StatisticsViewState`. */
data class StatisticsState(
    val isLoading: Boolean = true,
    val statistics: CacheStatistics = CacheStatistics(),
    val syncEnabled: Boolean = false,
    val isSyncing: Boolean = false,
    val lastSyncAt: java.time.Instant? = null,
    val syncMessage: String? = null
) : MviState {
    val canSync: Boolean get() = !isSyncing && syncEnabled
}

/** Port of `StatisticsViewAction`. */
sealed interface StatisticsAction : MviAction {
    data object Appeared : StatisticsAction
    data object Reload : StatisticsAction
    data class SyncToggled(val enabled: Boolean) : StatisticsAction
    data object SyncNowTapped : StatisticsAction

    /** "Sign out" was tapped: ask for confirmation first. */
    data object LogoutTapped : StatisticsAction

    /** The user confirmed the sign-out alert. */
    data object LogoutConfirmed : StatisticsAction

    /** The sign-out alert was dismissed. */
    data object LogoutCancelled : StatisticsAction
}

/** Port of `StatisticsAlert`: the coordinator turned errors into alerts. */
sealed interface StatisticsEffect : MviEffect {
    /** which button set an alert gets: the sign-out confirmation or a plain "OK" */
    enum class AlertKind { SIGN_OUT, FAILURE }

    data class ShowAlert(
        val title: String,
        val message: String,
        val kind: AlertKind = AlertKind.FAILURE
    ) : StatisticsEffect

    /** Port of `StatisticsCoordinatorEvent.logout`: the root drops the session. */
    data object Logout : StatisticsEffect
}

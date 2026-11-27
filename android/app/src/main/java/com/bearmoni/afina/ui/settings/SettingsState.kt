package com.bearmoni.afina.ui.settings

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import java.time.Instant

/** Port of `SettingsViewState` plus the sync fields the tab renders. */
data class SettingsState(
    val isSyncing: Boolean = false,
    val lastSyncAt: Instant? = null,
    val syncEnabled: Boolean = false,
    val syncMessage: String? = null,
    /** display name of the signed in user, `null` before the first lookup */
    val user: String? = null
) : MviState {
    val canSync: Boolean get() = !isSyncing && syncEnabled
}

/** Port of `SettingsViewAction`. */
sealed interface SettingsAction : MviAction {
    data object Appeared : SettingsAction
    data class SyncToggled(val enabled: Boolean) : SettingsAction
    data object SyncNowTapped : SettingsAction

    /** "Sign out" was tapped: ask for confirmation first. */
    data object LogoutTapped : SettingsAction

    /** The user confirmed the sign-out alert. */
    data object LogoutConfirmed : SettingsAction
}

/** Port of `SettingsCoordinatorEvent` and the coordinator's alerts. */
sealed interface SettingsEffect : MviEffect {
    /** which button set an alert gets: the sign-out confirmation or a plain "OK" */
    enum class AlertKind { SIGN_OUT, PLAIN }

    data class ShowAlert(
        val title: String,
        val message: String,
        val kind: AlertKind = AlertKind.PLAIN
    ) : SettingsEffect

    /** Port of `SettingsCoordinatorEvent.logout`: the root drops the session. */
    data object Logout : SettingsEffect
}
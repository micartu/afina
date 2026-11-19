package com.bearmoni.afina.ui.root

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.remote.LoggedInUser

/**
 * Root state: the app shows the login screen until a session exists, exactly
 * like `RootCoordinator` does on iOS.
 */
data class RootState(
    val isRestoring: Boolean = true,
    val user: LoggedInUser? = null,
    /** true when the refresh token was rejected while the app was running */
    val requiresLogin: Boolean = true
) : MviState {
    val isLoggedIn: Boolean get() = user != null
}

sealed interface RootAction : MviAction {
    data object Appeared : RootAction
    data object LoggedIn : RootAction

    /** the API answered 401/403 and the refresh did not help */
    data object SessionExpired : RootAction
    data object Logout : RootAction
    data object CancelLogin : RootAction
}

sealed interface RootEffect : MviEffect {
    data object Nothing : RootEffect
}

package com.bearmoni.afina.ui.login

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState

/** Port of `LoginViewState`. */
data class LoginState(
    val login: String = "",
    val password: String = "",
    val isBusy: Boolean = false,
    val errorMessage: String? = null
) : MviState {
    val canSubmit: Boolean
        get() = login.isNotBlank() && password.isNotEmpty() && !isBusy

    companion object {
        val initial = LoginState()
    }
}

/** Port of `LoginViewAction`. */
sealed interface LoginAction : MviAction {
    data class LoginChanged(val value: String) : LoginAction
    data class PasswordChanged(val value: String) : LoginAction
    data object Submit : LoginAction
}

/** One-off signals the login coordinator consumes (it used to be a Combine publisher). */
sealed interface LoginEffect : MviEffect {
    data object LoggedIn : LoginEffect

    /** only emitted by the re-login sheet when the user postpones signing in */
    data object Cancelled : LoginEffect
}

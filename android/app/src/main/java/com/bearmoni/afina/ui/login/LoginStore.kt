package com.bearmoni.afina.ui.login

import com.bearmoni.afina.R
import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CoroutineScope

/**
 * Port of `LoginViewStore`. The coordinator is replaced by the [LoginEffect]
 * channel: the screen owns no navigation knowledge.
 */
class LoginStore(
    private val auth: AuthService,
    private val strings: Strings,
    scope: CoroutineScope
) : MviStore<LoginState, LoginAction, LoginEffect>(LoginState.initial, scope) {

    override suspend fun reduce(action: LoginAction) {
        when (action) {
            is LoginAction.LoginChanged -> setState {
                it.copy(login = action.value, errorMessage = null)
            }

            is LoginAction.PasswordChanged -> setState {
                it.copy(password = action.value, errorMessage = null)
            }

            LoginAction.Submit -> submit()
        }
    }

    private fun submit() {
        val state = currentState
        if (!state.canSubmit) return
        setState { it.copy(isBusy = true, errorMessage = null) }

        launch {
            runCatching { auth.login(state.login, state.password) }
                .onSuccess {
                    setState { it.copy(isBusy = false, password = "") }
                    emit(LoginEffect.LoggedIn)
                }
                .onFailure { error ->
                    setState {
                        it.copy(
                            isBusy = false,
                            errorMessage = error.message ?: strings.get(R.string.login_failed)
                        )
                    }
                }
        }
    }

    /** "Not now" of the re-login sheet. */
    fun cancel() {
        emit(LoginEffect.Cancelled)
    }
}

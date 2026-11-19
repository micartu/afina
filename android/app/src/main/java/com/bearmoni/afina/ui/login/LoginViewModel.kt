package com.bearmoni.afina.ui.login

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.auth.AuthService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class LoginViewModel(auth: AuthService) :
    MviViewModel<LoginState, LoginAction, LoginEffect, LoginStore>(
        LoginStore(auth, CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate))
    ) {

    fun cancel() = store.cancel()

    companion object {
        fun factory(auth: AuthService): ViewModelProvider.Factory =
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <T : ViewModel> create(modelClass: Class<T>): T =
                    LoginViewModel(auth) as T
            }
    }
}

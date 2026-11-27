package com.bearmoni.afina.ui.login

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class LoginViewModel(auth: AuthService, strings: Strings) :
    MviViewModel<LoginState, LoginAction, LoginEffect, LoginStore>(
        LoginStore(auth, strings, CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate))
    ) {

    fun cancel() = store.cancel()

    companion object {
        fun factory(auth: AuthService, strings: Strings): ViewModelProvider.Factory =
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <T : ViewModel> create(modelClass: Class<T>): T =
                    LoginViewModel(auth, strings) as T
            }
    }
}

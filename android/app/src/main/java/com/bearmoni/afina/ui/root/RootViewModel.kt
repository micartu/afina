package com.bearmoni.afina.ui.root

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.auth.AuthService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class RootViewModel(auth: AuthService) :
    MviViewModel<RootState, RootAction, RootEffect, RootStore>(
        RootStore(auth, CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate))
    ) {
    companion object {
        fun factory(auth: AuthService): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T = RootViewModel(auth) as T
        }
    }
}

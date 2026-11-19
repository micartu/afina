package com.bearmoni.afina.ui.accounts

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class AccountsViewModel(cache: FinanceCache) :
    MviViewModel<AccountsState, AccountsAction, AccountsEffect, AccountsStore>(
        AccountsStore(cache, CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate))
    ) {
    companion object {
        fun factory(cache: FinanceCache): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T = AccountsViewModel(cache) as T
        }
    }
}

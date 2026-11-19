package com.bearmoni.afina.ui.account

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class AccountViewModel(accountId: String, cache: FinanceCache) :
    MviViewModel<AccountState, AccountAction, AccountEffect, AccountStore>(
        AccountStore(accountId, cache, CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate))
    ) {
    companion object {
        fun factory(accountId: String, cache: FinanceCache): ViewModelProvider.Factory =
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <T : ViewModel> create(modelClass: Class<T>): T =
                    AccountViewModel(accountId, cache) as T
            }
    }
}

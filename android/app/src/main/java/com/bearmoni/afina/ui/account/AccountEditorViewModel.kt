package com.bearmoni.afina.ui.account

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.FinanceRemoteService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class AccountEditorViewModel(
    account: FinanceAccount?,
    cache: FinanceCache,
    remote: FinanceRemoteService
) : MviViewModel<AccountEditorState, AccountEditorAction, AccountEditorEffect, AccountEditorStore>(
    AccountEditorStore(
        account = account,
        cache = cache,
        remote = remote,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    )
) {
    companion object {
        fun factory(
            account: FinanceAccount?,
            cache: FinanceCache,
            remote: FinanceRemoteService
        ): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T =
                AccountEditorViewModel(account, cache, remote) as T
        }
    }
}

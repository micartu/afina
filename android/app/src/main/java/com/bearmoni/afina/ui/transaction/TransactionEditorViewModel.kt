package com.bearmoni.afina.ui.transaction

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.FinanceRemoteService
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class TransactionEditorViewModel(
    context: TransactionEditorContext,
    cache: FinanceCache,
    remote: FinanceRemoteService
) : MviViewModel<TransactionEditorState, TransactionEditorAction, TransactionEditorEffect, TransactionEditorStore>(
    TransactionEditorStore(
        context = context,
        cache = cache,
        remote = remote,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    )
) {
    companion object {
        fun factory(
            context: TransactionEditorContext,
            cache: FinanceCache,
            remote: FinanceRemoteService
        ): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T =
                TransactionEditorViewModel(context, cache, remote) as T
        }
    }
}

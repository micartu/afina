package com.bearmoni.afina.ui.start

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.CoroutineScope

/** Port of `StartViewStore`. */
class StartStore(
    private val cache: FinanceCache,
    scope: CoroutineScope
) : MviStore<StartState, StartAction, StartEffect>(StartState.initial, scope) {

    override suspend fun reduce(action: StartAction) {
        when (action) {
            StartAction.Appeared, StartAction.Reload -> reload()

            is StartAction.QueryChanged -> setState { it.copy(query = action.query) }

            is StartAction.RangeChanged -> setState { it.copy(range = action.range) }

            is StartAction.TransactionTapped ->
                emit(StartEffect.OpenEditor(TransactionEditorContext.edit(action.transaction)))

            StartAction.CreateTransactionTapped -> {
                val accountId = currentState.allTransactions.firstOrNull()?.accountId
                    ?: currentState.accountsById.keys.firstOrNull()
                    ?: ""
                emit(StartEffect.OpenEditor(TransactionEditorContext.new(accountId)))
            }
        }
    }

    private suspend fun reload() {
        val accounts = cache.loadAccounts()
        val transactions = cache.loadTransactions()
        setState {
            it.copy(
                accountsById = accounts.associateBy { account -> account.id },
                allTransactions = transactions,
                isLoading = false
            )
        }
    }
}

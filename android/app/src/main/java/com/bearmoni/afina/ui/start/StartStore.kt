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

            // the range buttons and a custom period exclude each other
            is StartAction.RangeChanged -> setState {
                it.copy(
                    range = action.range,
                    filter = it.filter.copy(startDate = null, endDate = null)
                )
            }

            is StartAction.AccountFilterChanged -> setState {
                it.copy(filter = it.filter.copy(accountId = action.accountId))
            }

            is StartAction.UserFilterChanged -> setState {
                it.copy(filter = it.filter.copy(userId = action.userId))
            }

            is StartAction.DateFilterChanged -> setState {
                it.copy(filter = it.filter.copy(startDate = action.start, endDate = action.end))
            }

            StartAction.ResetFilters -> setState { it.copy(filter = StartFilter.NONE) }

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
        val users = cache.loadUsers().sortedBy { user -> user.displayName.lowercase() }
        setState {
            it.copy(
                accountsById = accounts.associateBy { account -> account.id },
                allTransactions = transactions,
                users = users,
                isLoading = false
            )
        }
    }
}

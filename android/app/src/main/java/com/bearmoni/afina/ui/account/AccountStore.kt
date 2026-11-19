package com.bearmoni.afina.ui.account

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlinx.coroutines.CoroutineScope

/** Port of `AccountTransactionsStore`. */
class AccountStore(
    private val accountId: String,
    private val cache: FinanceCache,
    scope: CoroutineScope
) : MviStore<AccountState, AccountAction, AccountEffect>(AccountState.initial(accountId), scope) {

    override suspend fun reduce(action: AccountAction) {
        when (action) {
            AccountAction.Appeared, AccountAction.Reload -> reload()

            AccountAction.EditAccountTapped -> {
                val account = currentState.account ?: reloadAndGetAccount() ?: return
                emit(AccountEffect.OpenAccountEditor(account))
            }

            is AccountAction.TransactionTapped ->
                emit(AccountEffect.OpenEditor(TransactionEditorContext.edit(action.transaction)))

            AccountAction.CreateTransactionTapped ->
                emit(AccountEffect.OpenEditor(TransactionEditorContext.new(accountId)))
        }
    }

    private suspend fun reload() {
        val account = cache.loadAccounts().firstOrNull { it.id == accountId }
        val transactions = cache.loadTransactions(accountId)
        setState {
            it.copy(
                account = account,
                transactions = transactions,
                isLoading = false
            )
        }
    }

    private suspend fun reloadAndGetAccount(): com.bearmoni.afina.data.model.FinanceAccount? =
        cache.loadAccounts().firstOrNull { it.id == accountId }
}

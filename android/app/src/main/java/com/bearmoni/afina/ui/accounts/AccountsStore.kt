package com.bearmoni.afina.ui.accounts

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlinx.coroutines.CoroutineScope

/** Port of `AccountsViewStore`. */
class AccountsStore(
    private val cache: FinanceCache,
    scope: CoroutineScope
) : MviStore<AccountsState, AccountsAction, AccountsEffect>(AccountsState.initial, scope) {

    override suspend fun reduce(action: AccountsAction) {
        when (action) {
            AccountsAction.Appeared, AccountsAction.Reload -> reload()

            is AccountsAction.AccountTapped -> emit(AccountsEffect.OpenAccount(action.account))

            AccountsAction.CreateAccountTapped -> emit(AccountsEffect.OpenAccountEditor)

            is AccountsAction.CreateTransactionTapped ->
                emit(AccountsEffect.OpenEditor(TransactionEditorContext.new(action.account.id)))
        }
    }

    private suspend fun reload() {
        val accounts = cache.loadAccounts()
        val transactions = cache.loadTransactions()
        setState {
            it.copy(
                accounts = accounts,
                transactionsByAccount = transactions.groupBy { transaction -> transaction.accountId },
                isLoading = false
            )
        }
    }
}

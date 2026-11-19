package com.bearmoni.afina.ui.accounts

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlin.math.abs

/** the balance of an account for a set of transactions */
data class AccountSummary(
    val account: FinanceAccount,
    val income: Double,
    val expense: Double
) {
    /** opening balance plus everything that happened */
    val balance: Double get() = account.initialBalance + income - expense
}

/** Port of `AccountsViewState`. */
data class AccountsState(
    val isLoading: Boolean = true,
    val accounts: List<FinanceAccount> = emptyList(),
    val transactionsByAccount: Map<String, List<FinanceTransaction>> = emptyMap()
) : MviState {

    val summaries: List<AccountSummary>
        get() = accounts.map { account ->
            val transactions = transactionsByAccount[account.id].orEmpty()
            AccountSummary(
                account = account,
                income = transactions.filter { it.kind.isIncome }.sumOf { abs(it.amount) },
                expense = transactions.filter { it.kind.isExpense }.sumOf { abs(it.amount) }
            )
        }

    val totalBalance: Double get() = summaries.sumOf { it.balance }

    val currencyCode: String get() = accounts.firstOrNull()?.currency ?: "EUR"

    companion object {
        val initial = AccountsState()
    }
}

/** Port of `AccountsViewAction`. */
sealed interface AccountsAction : MviAction {
    data object Appeared : AccountsAction
    data object Reload : AccountsAction
    data class AccountTapped(val account: FinanceAccount) : AccountsAction
    data object CreateAccountTapped : AccountsAction
    data class CreateTransactionTapped(val account: FinanceAccount) : AccountsAction
}

/** Port of the `AccountsCoordinator` routes. */
sealed interface AccountsEffect : MviEffect {
    data class OpenAccount(val account: FinanceAccount) : AccountsEffect
    data object OpenAccountEditor : AccountsEffect
    data class OpenEditor(val context: TransactionEditorContext) : AccountsEffect
}

package com.bearmoni.afina.ui.accounts

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlin.math.abs

/**
 * The balance of an account for a set of transactions.
 * Port of `AccountSummary` in `AccountsViewStore.swift`.
 */
data class AccountSummary(
    val account: FinanceAccount,
    /** absolute sum of the income legs */
    val income: Double,
    /** absolute sum of the expense legs */
    val expense: Double,
    /**
     * The signed flows of this account, transfers included: a transfer leg is negative on the
     * source account and positive on the target.
     */
    val net: Double
) {
    /**
     * Opening balance plus everything that happened.
     *
     * Mirrors the iOS store, which sums the raw amounts:
     * `account.initialBalance + items.reduce(0) { $0 + $1.amount }`.
     *
     * It must not be derived from `income - expense`: those two only cover the `Income` and
     * `Expense` kinds, so every transfer leg would be dropped. An account that mostly moved
     * money around then showed a balance off by the whole transferred volume, while the total
     * across all accounts still looked right because the two legs of a transfer cancel out.
     */
    val balance: Double get() = account.initialBalance + net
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
                expense = transactions.filter { it.kind.isExpense }.sumOf { abs(it.amount) },
                net = transactions.sumOf { it.amount }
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

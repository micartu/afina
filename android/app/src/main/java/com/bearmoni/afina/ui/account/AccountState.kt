package com.bearmoni.afina.ui.account

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlin.math.abs

/** Port of `AccountTransactionsViewState`. */
data class AccountState(
    val accountId: String = "",
    val isLoading: Boolean = true,
    val account: FinanceAccount? = null,
    val transactions: List<FinanceTransaction> = emptyList()
) : MviState {

    val income: Double get() = transactions.filter { it.kind.isIncome }.sumOf { abs(it.amount) }
    val expense: Double get() = transactions.filter { it.kind.isExpense }.sumOf { abs(it.amount) }

    /** opening balance plus the flows of this account */
    val balance: Double get() = (account?.initialBalance ?: 0.0) + income - expense

    val currencyCode: String get() = account?.currency ?: "EUR"

    companion object {
        fun initial(accountId: String) = AccountState(accountId = accountId)
    }
}

/** Port of `AccountTransactionsAction`. */
sealed interface AccountAction : MviAction {
    data object Appeared : AccountAction
    data object Reload : AccountAction
    data object EditAccountTapped : AccountAction
    data class TransactionTapped(val transaction: FinanceTransaction) : AccountAction
    data object CreateTransactionTapped : AccountAction
}

/** Port of the `AccountCoordinator` routes. */
sealed interface AccountEffect : MviEffect {
    data class OpenAccountEditor(val account: FinanceAccount) : AccountEffect
    data class OpenEditor(val context: TransactionEditorContext) : AccountEffect
    data object Deleted : AccountEffect
}

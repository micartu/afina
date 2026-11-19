package com.bearmoni.afina.ui.start

import com.bearmoni.afina.data.model.FinanceTransaction

/**
 * Either a new record or an existing one (`TransactionEditorContext`).
 * Shared by the Start and the Accounts flows.
 */
data class TransactionEditorContext(
    /** unique per presentation, so a sheet re-opens for a new record */
    val id: String,
    /** null means "create a new transaction" */
    val transaction: FinanceTransaction?,
    val preselectedAccountId: String
) {
    val isNew: Boolean get() = transaction == null

    companion object {
        fun new(accountId: String): TransactionEditorContext = TransactionEditorContext(
            id = FinanceTransaction.newId(),
            transaction = null,
            preselectedAccountId = accountId
        )

        fun edit(transaction: FinanceTransaction): TransactionEditorContext = TransactionEditorContext(
            id = transaction.id,
            transaction = transaction,
            preselectedAccountId = transaction.accountId
        )
    }
}

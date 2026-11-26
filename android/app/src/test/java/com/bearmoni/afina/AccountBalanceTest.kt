package com.bearmoni.afina

import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.ui.account.AccountState
import com.bearmoni.afina.ui.accounts.AccountsState
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant

/**
 * Balance arithmetic on the Accounts and Account screens.
 *
 * Both screens must agree with the iOS stores, which compute
 * `initialBalance + transactions.reduce(0) { $0 + $1.amount }`.
 */
class AccountBalanceTest {

    private fun account(id: String, opening: Double = 0.0) = FinanceAccount(
        id = id,
        familyId = "fam-1",
        name = id,
        kind = AccountKind.CHECKING,
        currency = "RUB",
        initialBalance = opening
    )

    private fun tx(id: String, accountId: String, amount: Double, kind: TransactionKind) =
        FinanceTransaction(
            id = id,
            accountId = accountId,
            amount = amount,
            date = Instant.parse("2026-11-16T10:00:00Z"),
            details = id,
            kind = kind
        )

    /**
     * The regression: an account whose money mostly moves through transfers.
     * Ignoring the transfer legs made the balance drift by their whole net value.
     */
    @Test
    fun transferLegsCountTowardsTheAccountBalance() {
        val transactions = listOf(
            tx("i1", "alpha", 100.0, TransactionKind.INCOME),
            tx("e1", "alpha", -30.0, TransactionKind.EXPENSE),
            tx("t-out", "alpha", -5_000.0, TransactionKind.TRANSFER),
            tx("t-in", "alpha", 4_000.0, TransactionKind.TRANSFER)
        )

        val account = account("alpha", opening = 10.0)
        val summary = AccountsState(
            isLoading = false,
            accounts = listOf(account),
            transactionsByAccount = mapOf("alpha" to transactions)
        ).summaries.single()

        // iOS: 10 + 100 - 30 - 5000 + 4000
        assertEquals(-920.0, summary.balance, 0.001)
        // the informational split still only covers income/expense
        assertEquals(100.0, summary.income, 0.001)
        assertEquals(30.0, summary.expense, 0.001)
    }

    @Test
    fun accountScreenMatchesTheSummaryBalance() {
        val transactions = listOf(
            tx("i1", "alpha", 100.0, TransactionKind.INCOME),
            tx("e1", "alpha", -30.0, TransactionKind.EXPENSE),
            tx("t-out", "alpha", -5_000.0, TransactionKind.TRANSFER),
            tx("t-in", "alpha", 4_000.0, TransactionKind.TRANSFER)
        )
        val account = account("alpha", opening = 10.0)

        val summaryBalance = AccountsState(
            isLoading = false,
            accounts = listOf(account),
            transactionsByAccount = mapOf("alpha" to transactions)
        ).summaries.single().balance

        val screenBalance = AccountState(
            accountId = "alpha",
            isLoading = false,
            account = account,
            transactions = transactions
        ).balance

        assertEquals(-920.0, screenBalance, 0.001)
        assertEquals(summaryBalance, screenBalance, 0.001)
    }

    /** A transfer between two accounts of the family moves the total by nothing. */
    @Test
    fun totalIsUnaffectedByTransfersButEachAccountMoves() {
        val transactions = listOf(
            tx("t-out", "a", -1_000.0, TransactionKind.TRANSFER),
            tx("t-in", "b", 1_000.0, TransactionKind.TRANSFER)
        )
        val state = AccountsState(
            isLoading = false,
            accounts = listOf(account("a"), account("b")),
            transactionsByAccount = mapOf(
                "a" to transactions.filter { it.accountId == "a" },
                "b" to transactions.filter { it.accountId == "b" }
            )
        )

        assertEquals(-1_000.0, state.summaries.first { it.account.id == "a" }.balance, 0.001)
        assertEquals(1_000.0, state.summaries.first { it.account.id == "b" }.balance, 0.001)
        assertEquals(0.0, state.totalBalance, 0.001)
    }
}

package com.bearmoni.afina

import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.ui.start.ChartRange
import com.bearmoni.afina.ui.start.StartState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** The pure logic of the Start screen: filtering, totals and diagram buckets. */
class StartStateTest {

    private val zone = ZoneId.systemDefault()

    private fun date(day: Int): Instant =
        LocalDate.of(2026, 11, day).atStartOfDay(zone).toInstant()

    private fun tx(
        id: String,
        day: Int,
        amount: Double,
        kind: TransactionKind,
        details: String = "x"
    ) = FinanceTransaction(
        id = id,
        accountId = "acc-1",
        amount = amount,
        date = date(day),
        details = details,
        kind = kind
    )

    @Test
    fun bucketsSplitIncomeAndExpensePerDay() {
        val transactions = listOf(
            tx("a", 3, 100.0, TransactionKind.INCOME),
            tx("b", 3, -40.0, TransactionKind.EXPENSE),
            tx("c", 4, -10.0, TransactionKind.EXPENSE)
        )
        val buckets = StartState.makeBuckets(
            transactions,
            ChartRange.CURRENT_MONTH,
            now = LocalDate.of(2026, 11, 15),
            zone = zone
        )

        assertEquals(30, buckets.size)
        assertEquals(100.0, buckets[2].income, 0.001)
        assertEquals(40.0, buckets[2].expense, 0.001)
        assertEquals(10.0, buckets[3].expense, 0.001)
        assertTrue(buckets[4].isEmpty)
    }

    @Test
    fun yearRangeUsesOneBucketPerMonth() {
        val buckets = StartState.makeBuckets(
            listOf(tx("a", 3, 100.0, TransactionKind.INCOME)),
            ChartRange.CURRENT_YEAR,
            now = LocalDate.of(2026, 11, 15),
            zone = zone
        )
        assertEquals(12, buckets.size)
        assertEquals(100.0, buckets[10].income, 0.001)
    }

    @Test
    fun totalsIgnoreTransfers() {
        val state = StartState(
            range = ChartRange.CURRENT_MONTH,
            referenceDate = LocalDate.of(2026, 11, 15),
            allTransactions = listOf(
                tx("a", 2, 100.0, TransactionKind.INCOME),
                tx("b", 2, -30.0, TransactionKind.EXPENSE),
                tx("c", 2, -50.0, TransactionKind.TRANSFER)
            )
        )
        assertEquals(100.0, state.totalIncome, 0.001)
        assertEquals(30.0, state.totalExpense, 0.001)
        assertEquals(70.0, state.net, 0.001)
    }

    @Test
    fun queryFiltersByDescriptionAndKind() {
        val state = StartState(
            query = "coffee",
            referenceDate = LocalDate.of(2026, 11, 15),
            allTransactions = listOf(
                tx("a", 2, -3.0, TransactionKind.EXPENSE, "Coffee to go"),
                tx("b", 2, -5.0, TransactionKind.EXPENSE, "Bus")
            )
        )
        assertEquals(1, state.visibleTransactions.size)
        assertEquals("a", state.visibleTransactions.first().id)
    }
}

package com.bearmoni.afina

import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.ui.start.ChartRange
import com.bearmoni.afina.ui.start.StartFilter
import com.bearmoni.afina.ui.start.StartState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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

    @Test
    fun totalsAndBucketsFollowTheQuery() {
        val state = StartState(
            query = "coffee",
            referenceDate = LocalDate.of(2026, 11, 15),
            allTransactions = listOf(
                tx("a", 2, 100.0, TransactionKind.INCOME, "Coffee refund"),
                tx("b", 2, 500.0, TransactionKind.INCOME, "Salary"),
                tx("c", 2, -30.0, TransactionKind.EXPENSE, "Coffee beans")
            )
        )
        assertEquals(100.0, state.totalIncome, 0.001)
        assertEquals(30.0, state.totalExpense, 0.001)
        assertEquals(70.0, state.net, 0.001)
        assertEquals(100.0, state.buckets[1].income, 0.001)
        assertEquals(30.0, state.buckets[1].expense, 0.001)
    }

    @Test
    fun accountFilterMatchesTheTargetAccountToo() {
        val state = StartState(
            referenceDate = LocalDate.of(2026, 11, 15),
            filter = StartFilter(accountId = "acc-2"),
            allTransactions = listOf(
                tx("a", 2, -10.0, TransactionKind.EXPENSE),
                tx("b", 2, -20.0, TransactionKind.TRANSFER).copy(targetAccountId = "acc-2")
            )
        )
        assertEquals(1, state.visibleTransactions.size)
        assertEquals("b", state.visibleTransactions.first().id)
    }

    @Test
    fun memberFilterKeepsOnlyTheirOperations() {
        val state = StartState(
            referenceDate = LocalDate.of(2026, 11, 15),
            filter = StartFilter(userId = "u-1"),
            allTransactions = listOf(
                tx("a", 2, -10.0, TransactionKind.EXPENSE).copy(actorUserId = "u-1"),
                tx("b", 2, -20.0, TransactionKind.EXPENSE).copy(actorUserId = "u-2"),
                tx("c", 2, -30.0, TransactionKind.EXPENSE)
            )
        )
        assertEquals(1, state.visibleTransactions.size)
        assertEquals("a", state.visibleTransactions.first().id)
        assertEquals(10.0, state.totalExpense, 0.001)
    }

    @Test
    fun customPeriodReplacesTheRange() {
        val state = StartState(
            range = ChartRange.CURRENT_MONTH,
            referenceDate = LocalDate.of(2026, 11, 15),
            filter = StartFilter(
                startDate = LocalDate.of(2026, 9, 1),
                endDate = LocalDate.of(2026, 9, 30)
            ),
            allTransactions = listOf(
                tx("a", 3, -10.0, TransactionKind.EXPENSE),
                FinanceTransaction(
                    id = "b",
                    accountId = "acc-1",
                    amount = -20.0,
                    date = LocalDate.of(2026, 9, 20).atStartOfDay(zone).toInstant(),
                    details = "x",
                    kind = TransactionKind.EXPENSE
                )
            )
        )
        assertEquals(null, state.selectedRange)
        assertEquals(1, state.visibleTransactions.size)
        assertEquals("b", state.visibleTransactions.first().id)
        // 30 days of September: one bar per day
        assertEquals(30, state.buckets.size)
    }

    @Test
    fun customPeriodGranularityFollowsItsLength() {
        fun interval(days: Long) = LocalDate.of(2026, 1, 1).atStartOfDay(zone).toInstant()..
            LocalDate.of(2026, 1, 1).plusDays(days).atStartOfDay(zone).toInstant().minusNanos(1)

        assertEquals(java.time.temporal.ChronoUnit.DAYS, StartState.componentFor(interval(30)))
        assertEquals(java.time.temporal.ChronoUnit.MONTHS, StartState.componentFor(interval(200)))
        assertEquals(java.time.temporal.ChronoUnit.YEARS, StartState.componentFor(interval(2000)))
    }

    @Test
    fun anEmptyFilterIsInactive() {
        assertTrue(!StartFilter.NONE.isActive)
        assertTrue(StartFilter(accountId = "acc-1").isActive)
        assertTrue(StartFilter(startDate = LocalDate.of(2026, 11, 1)).isActive)
        assertNull(StartFilter.NONE.interval())
    }
}

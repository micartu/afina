package com.bearmoni.afina

import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.ui.common.Strings
import com.bearmoni.afina.ui.reports.ReportGrouping
import com.bearmoni.afina.ui.reports.ReportPeriod
import com.bearmoni.afina.ui.reports.ReportRow
import com.bearmoni.afina.ui.reports.ReportsBuilder
import com.bearmoni.afina.ui.reports.reportSums
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * The report is a plain function of the cached records, so the levels, the
 * sums and the period filter are checked without any UI. Mirrors the Swift
 * `ReportsBuilderTests`.
 */
class ReportsBuilderTest {

    private val zone = ZoneId.systemDefault()
    private val now = LocalDate.of(2026, 3, 17)
    private val strings = Strings.forTests()

    private fun date(day: Int): Instant =
        LocalDate.of(2026, 3, day).atStartOfDay(zone).toInstant()

    private fun tx(
        id: String,
        amount: Double,
        categoryId: String? = null,
        actorUserId: String? = null,
        accountId: String = "acc-main",
        kind: TransactionKind = TransactionKind.EXPENSE,
        day: Int = 10
    ) = FinanceTransaction(
        id = id,
        accountId = accountId,
        categoryId = categoryId,
        actorUserId = actorUserId,
        amount = amount,
        date = date(day),
        details = id,
        kind = kind
    )

    private val accounts = listOf(
        FinanceAccount("acc-main", "fam-1", "Main", com.bearmoni.afina.data.model.AccountKind.CHECKING, "EUR", 0.0),
        FinanceAccount("acc-cash", "fam-1", "Cash", com.bearmoni.afina.data.model.AccountKind.CASH, "EUR", 0.0)
    )
    private val users = listOf(FinanceUser("user-anna", "fam-1", "a@example.com", "Anna"))
    private val categories = listOf(FinanceCategory("cat-groceries", "Groceries"))

    private fun rows(
        transactions: List<FinanceTransaction>,
        grouping: Set<ReportGrouping>,
        period: ReportPeriod = ReportPeriod.LAST_MONTH,
        userFilter: String? = null
    ): List<ReportRow> = ReportsBuilder.rows(
        transactions = transactions,
        users = users,
        accounts = accounts,
        categories = categories,
        grouping = grouping,
        interval = period.interval(now = now, zone = zone),
        strings = strings,
        userFilter = userFilter
    )

    private val List<ReportRow>.groups: List<ReportRow.Group>
        get() = filterIsInstance<ReportRow.Group>()

    private val List<ReportRow>.operationIds: List<String>
        get() = filterIsInstance<ReportRow.Operation>().map { it.transaction.id }

    @Test
    fun theDefaultPeriodRunsFromTheFirstDayOfTheMonthThroughToday() {
        val interval = ReportPeriod.LAST_MONTH.interval(now, zone)

        assertEquals(date(1), interval.start)
        // the end covers the whole of today
        assertEquals(LocalDate.of(2026, 3, 18).atStartOfDay(zone).toInstant().minusNanos(1), interval.endInclusive)
    }

    @Test
    fun thePreviousMonthCoversTheWholeMonth() {
        val interval = ReportPeriod.PREVIOUS_MONTH.interval(now, zone)

        assertEquals(LocalDate.of(2026, 2, 1).atStartOfDay(zone).toInstant(), interval.start)
        assertEquals(LocalDate.of(2026, 3, 1).atStartOfDay(zone).toInstant().minusNanos(1), interval.endInclusive)
    }

    @Test
    fun operationsOutsideThePeriodAreDropped() {
        val before = tx("before", -10.0, day = 28).copy(
            date = LocalDate.of(2026, 2, 28).atStartOfDay(zone).toInstant()
        )

        val rows = rows(listOf(tx("inside", -10.0, day = 5), before, tx("future", -10.0, day = 25)), setOf(ReportGrouping.CATEGORY))

        assertEquals(listOf("inside"), rows.operationIds)
    }

    @Test
    fun groupingByCategorySumsTheOperationsOfEachGroup() {
        val rows = rows(
            listOf(
                tx("a", -10.0, categoryId = "cat-groceries"),
                tx("b", -15.0, categoryId = "cat-groceries"),
                tx("c", -7.0)
            ),
            setOf(ReportGrouping.CATEGORY)
        )

        val groups = rows.groups
        assertEquals(2, groups.size)
        // the biggest bucket comes first
        assertEquals("Groceries", groups[0].title)
        assertEquals(-25.0, groups[0].total, 0.001)
        assertEquals(2, groups[0].count)
        assertEquals(0, groups[0].depth)
        assertEquals(strings.get(R.string.reports_no_category), groups[1].title)
        assertEquals(-7.0, groups[1].total, 0.001)
        assertEquals(3, rows.operationIds.size)
    }

    @Test
    fun groupingByUserAndAccountNestsTheLevelsInTheirFixedOrder() {
        val rows = rows(
            listOf(
                tx("a", -10.0, categoryId = "cat-groceries", actorUserId = "user-anna", accountId = "acc-main"),
                tx("b", -5.0, categoryId = "cat-groceries", accountId = "acc-cash")
            ),
            setOf(ReportGrouping.CATEGORY, ReportGrouping.USER, ReportGrouping.ACCOUNT)
        )

        val groups = rows.groups
        // the category, then a user, the accounts of that user, then the user
        // without a name and its accounts
        assertEquals(listOf(0, 1, 2, 1, 2), groups.map { it.depth })
        assertEquals(
            listOf(
                ReportGrouping.CATEGORY,
                ReportGrouping.USER,
                ReportGrouping.ACCOUNT,
                ReportGrouping.USER,
                ReportGrouping.ACCOUNT
            ),
            groups.map { it.grouping }
        )
        assertEquals(
            listOf("Groceries", "Anna", "Main", strings.get(R.string.reports_no_user), "Cash"),
            groups.map { it.title }
        )
        assertEquals("every group path is unique", groups.size, groups.map { it.path }.toSet().size)
    }

    @Test
    fun theSelectionOrderDoesNotChangeTheNesting() {
        val rows = rows(
            listOf(tx("a", -10.0, categoryId = "cat-groceries", accountId = "acc-main")),
            setOf(ReportGrouping.ACCOUNT, ReportGrouping.CATEGORY)
        )

        assertEquals(
            listOf(ReportGrouping.CATEGORY, ReportGrouping.ACCOUNT),
            rows.groups.map { it.grouping }
        )
    }

    @Test
    fun withoutAGroupingEveryOperationIsListedNewestFirst() {
        val rows = rows(listOf(tx("old", -10.0, day = 5), tx("new", -5.0, day = 12)), emptySet())

        assertTrue(rows.groups.isEmpty())
        assertEquals(listOf("new", "old"), rows.operationIds)
    }

    @Test
    fun anUnknownRecordIsShownAsUnknownInsteadOfDisappearing() {
        val rows = rows(listOf(tx("a", -10.0, categoryId = "cat-gone")), setOf(ReportGrouping.CATEGORY))

        assertEquals(listOf(strings.get(R.string.reports_unknown_category)), rows.groups.map { it.title })
    }

    @Test
    fun anEmptyPeriodProducesNoRows() {
        val rows = rows(listOf(tx("a", -10.0, day = 1)), setOf(ReportGrouping.CATEGORY), ReportPeriod.PREVIOUS_YEAR)

        assertTrue(rows.isEmpty())
    }

    @Test
    fun everyAccountGetsItsOwnGroup() {
        val rows = rows(
            listOf(tx("a", -10.0, accountId = "acc-main"), tx("b", -10.0, accountId = "acc-cash")),
            setOf(ReportGrouping.ACCOUNT)
        )

        assertEquals(setOf("Main", "Cash"), rows.groups.map { it.title }.toSet())
    }

    // MARK: member filter

    @Test
    fun theMemberFilterKeepsOnlyTheOperationsOfThatMember() {
        val transactions = listOf(
            tx("a", -10.0, actorUserId = "user-anna"),
            tx("b", -20.0, actorUserId = "user-bob")
        )

        val all = rows(transactions, setOf())
        val anna = rows(transactions, setOf(), userFilter = "user-anna")

        assertEquals(setOf("a", "b"), all.operationIds.toSet())
        assertEquals(listOf("a"), anna.operationIds)
    }

    @Test
    fun theMemberFilterAlsoLimitsTheGroupSums() {
        val transactions = listOf(
            tx("a", -10.0, categoryId = "cat-groceries", actorUserId = "user-anna"),
            tx("b", -25.0, categoryId = "cat-groceries", actorUserId = "user-bob")
        )

        val groups = rows(
            transactions,
            setOf(ReportGrouping.CATEGORY),
            userFilter = "user-anna"
        ).groups

        assertEquals(1, groups.size)
        assertEquals("Groceries", groups.first().title)
        assertEquals(-10.0, groups.first().total, 0.001)
        assertEquals(1, groups.first().count)
    }

    @Test
    fun theShownOperationsAndTheRowsAgree() {
        val transactions = listOf(
            tx("a", -10.0, actorUserId = "user-anna"),
            tx("b", -20.0, actorUserId = "user-bob"),
            // this one lies after today, so the period drops it: the member
            // filter must not resurrect it
            tx("c", -30.0, actorUserId = "user-anna", day = 25)
        )
        val interval = ReportPeriod.LAST_MONTH.interval(now, zone)

        val shown = ReportsBuilder.shown(transactions, interval, "user-anna")
        val listed = rows(transactions, setOf(), userFilter = "user-anna").operationIds

        assertEquals(listOf("a"), shown.map { it.id })
        assertEquals(shown.map { it.id }, listed)
    }

    @Test
    fun aMemberWithoutOperationsProducesAnEmptyReport() {
        val transactions = listOf(tx("a", -10.0, actorUserId = "user-bob"))

        val built = rows(transactions, setOf(ReportGrouping.CATEGORY), userFilter = "user-anna")

        assertTrue(built.isEmpty())
    }

    @Test
    fun theSumsSplitIncomeAndExpense() {
        val sums = listOf(
            tx("a", 100.0, kind = TransactionKind.INCOME),
            tx("b", -40.0),
            tx("c", -70.0)
        ).reportSums()

        assertEquals(-10.0, sums.total, 0.001)
        assertEquals(100.0, sums.income, 0.001)
        assertEquals(-110.0, sums.expense, 0.001)
    }
}

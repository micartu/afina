package com.bearmoni.afina.ui.start

import com.bearmoni.afina.R
import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs

/** The range buttons under the bar diagram (`ChartRange`); [titleRes] is the label */
enum class ChartRange(val titleRes: Int) {
    CURRENT_MONTH(R.string.range_current_month),
    LAST_MONTH(R.string.range_last_month),
    LAST_THREE_MONTHS(R.string.range_last_three_months),
    CURRENT_YEAR(R.string.range_current_year),
    LAST_YEAR(R.string.range_last_year);

    /** the interval shown by the diagram and used to filter the operations */
    fun interval(now: LocalDate = LocalDate.now()): ClosedRange<Instant> = when (this) {
        CURRENT_MONTH -> monthRange(now)
        LAST_MONTH -> monthRange(now.minusMonths(1))
        LAST_THREE_MONTHS -> startOf(now.minusMonths(2))..endOf(now)
        CURRENT_YEAR -> yearRange(now)
        LAST_YEAR -> yearRange(now.minusYears(1))
    }

    /** one bar per day / month depending on the span */
    val bucket: ChronoUnit
        get() = when (this) {
            CURRENT_MONTH, LAST_MONTH, LAST_THREE_MONTHS -> ChronoUnit.DAYS
            CURRENT_YEAR, LAST_YEAR -> ChronoUnit.MONTHS
        }

    private fun monthRange(date: LocalDate): ClosedRange<Instant> =
        startOf(date.withDayOfMonth(1))..endOf(date.withDayOfMonth(1).plusMonths(1).minusDays(1))

    private fun yearRange(date: LocalDate): ClosedRange<Instant> =
        startOf(date.withDayOfYear(1))..endOf(LocalDate.of(date.year, 12, 31))

    private fun startOf(date: LocalDate): Instant =
        date.atStartOfDay(ZoneId.systemDefault()).toInstant()

    private fun endOf(date: LocalDate): Instant =
        date.plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().minusNanos(1)

    companion object {
        /** everything happens in one place so the buckets and the filter agree */
        fun fromName(name: String?): ChartRange = entries.firstOrNull { it.name == name } ?: CURRENT_MONTH
    }
}

/**
 * The extra filters of the start screen (`StartFilter`).
 *
 * The range buttons pick the period; the filter sheet narrows the operations
 * down to one account and/or one family member, or replaces the period with a
 * custom interval. Every chosen filter narrows the list, the totals and the
 * bar diagram at once.
 */
data class StartFilter(
    /** the account the operations are limited to, `null` for every account */
    val accountId: String? = null,
    /** the family member the operations are limited to, `null` for everyone */
    val userId: String? = null,
    /** the first day of the custom period, `null` while the range buttons are used */
    val startDate: LocalDate? = null,
    /** the last day of the custom period, included in the period */
    val endDate: LocalDate? = null
) {
    val isDateActive: Boolean get() = startDate != null || endDate != null

    /** at least one filter is chosen: the filter button is tinted then */
    val isActive: Boolean get() = accountId != null || userId != null || isDateActive

    /**
     * The interval of the custom period, `null` while the range buttons are used.
     * One open end is enough: a single day is the smallest period.
     */
    fun interval(zone: ZoneId = ZoneId.systemDefault()): ClosedRange<Instant>? {
        val first = startDate ?: endDate ?: return null
        val last = endDate ?: first
        val from = minOf(first, last).atStartOfDay(zone).toInstant()
        // the last day belongs to the period as well
        val to = maxOf(first, last).plusDays(1).atStartOfDay(zone).toInstant().minusNanos(1)
        return from..to
    }

    companion object {
        val NONE = StartFilter()
    }
}

/** A single green/red bar of the money flow diagram (`FlowBucket`). */
data class FlowBucket(
    val id: String,
    val date: LocalDate,
    val title: String,
    val income: Double = 0.0,
    val expense: Double = 0.0
) {
    val net: Double get() = income - expense
    val isEmpty: Boolean get() = income == 0.0 && expense == 0.0
}

/** Port of `StartViewState`. */
data class StartState(
    val query: String = "",
    val range: ChartRange = ChartRange.CURRENT_MONTH,
    val filter: StartFilter = StartFilter.NONE,
    val isLoading: Boolean = true,
    val allTransactions: List<FinanceTransaction> = emptyList(),
    val accountsById: Map<String, FinanceAccount> = emptyMap(),
    /** the family members the filter sheet offers */
    val users: List<FinanceUser> = emptyList(),
    /**
     * Reference day of the selected window: the store sets it when the screen
     * appears so the diagram and the list always agree.
     */
    val referenceDate: LocalDate = LocalDate.now()
) : MviState {

    /**
     * The period of the screen: the custom one of the filter sheet wins over
     * the range buttons.
     */
    val interval: ClosedRange<Instant>
        get() = filter.interval() ?: range.interval(referenceDate)

    /**
     * The period the diagram is bucketed by: a custom period is not one of the
     * ranges, so its granularity follows its own length.
     */
    val bucketComponent: ChronoUnit
        get() = filter.interval()?.let { componentFor(it) } ?: range.bucket

    /** the range button to highlight, none while a custom period is chosen */
    val selectedRange: ChartRange?
        get() = if (filter.isDateActive) null else range

    /** the operations of the period, before the search and the filters */
    val filteredByRange: List<FinanceTransaction>
        get() {
            // a half open window: the last day belongs to the range as well
            val period = interval
            return allTransactions.filter { it.date >= period.start && it.date <= period.endInclusive }
        }

    /**
     * The operations left after the period, the search and the filters.
     * Everything the screen shows — the rows, the totals and the diagram —
     * is derived from this list.
     */
    val filteredTransactions: List<FinanceTransaction>
        get() = filteredByRange.filter { transaction ->
            transaction.matches(query) &&
                matchesAccount(transaction) &&
                matchesUser(transaction)
        }

    private fun matchesAccount(transaction: FinanceTransaction): Boolean {
        val accountId = filter.accountId ?: return true
        return transaction.accountId == accountId || transaction.targetAccountId == accountId
    }

    private fun matchesUser(transaction: FinanceTransaction): Boolean {
        val userId = filter.userId ?: return true
        return transaction.actorUserId == userId
    }

    val visibleTransactions: List<FinanceTransaction>
        get() = filteredTransactions

    val buckets: List<FlowBucket>
        get() = makeBuckets(filteredTransactions, interval, bucketComponent)

    val totalIncome: Double
        get() = filteredTransactions.filter { it.kind.isIncome }.sumOf { abs(it.amount) }

    val totalExpense: Double
        get() = filteredTransactions.filter { it.kind.isExpense }.sumOf { abs(it.amount) }

    val net: Double get() = totalIncome - totalExpense

    fun accountName(transaction: FinanceTransaction): String? =
        accountsById[transaction.accountId]?.name

    /** the accounts the filter sheet offers, by name */
    val accounts: List<FinanceAccount>
        get() = accountsById.values.sortedBy { it.name.lowercase(Locale.getDefault()) }

    val currencyCode: String
        get() = accountsById.values.firstOrNull()?.currency ?: "EUR"

    companion object {
        val initial = StartState()

        /**
         * A custom period is not one of the ranges: a day per bar up to two
         * months, a month per bar up to three years, a year per bar beyond that.
         */
        fun componentFor(interval: ClosedRange<Instant>): ChronoUnit {
            val days = Duration.between(interval.start, interval.endInclusive).toDays()
            return when {
                days <= 62 -> ChronoUnit.DAYS
                days <= 3 * 365 -> ChronoUnit.MONTHS
                else -> ChronoUnit.YEARS
            }
        }

        /** groups the records into the buckets of the selected range */
        fun makeBuckets(
            transactions: List<FinanceTransaction>,
            range: ChartRange,
            now: LocalDate = LocalDate.now(),
            zone: ZoneId = ZoneId.systemDefault()
        ): List<FlowBucket> = makeBuckets(transactions, range.interval(now), range.bucket, zone)

        /** groups the records into the buckets of the period */
        fun makeBuckets(
            transactions: List<FinanceTransaction>,
            interval: ClosedRange<Instant>,
            component: ChronoUnit,
            zone: ZoneId = ZoneId.systemDefault()
        ): List<FlowBucket> {
            // all buckets of the interval, so empty days stay visible
            val keys = mutableListOf<LocalDate>()
            var cursor = interval.start.atZone(zone).toLocalDate()
            val last = interval.endInclusive.atZone(zone).toLocalDate()
            while (!cursor.isAfter(last)) {
                keys.add(cursor)
                cursor = when (component) {
                    ChronoUnit.DAYS -> cursor.plusDays(1)
                    ChronoUnit.MONTHS -> cursor.plusMonths(1)
                    else -> cursor.plusYears(1)
                }
            }

            val buckets = keys.map { date ->
                FlowBucket(
                    id = date.toString(),
                    date = date,
                    title = when (component) {
                        ChronoUnit.DAYS -> date.dayOfMonth.toString()
                        ChronoUnit.MONTHS -> date.month.getDisplayName(TextStyle.SHORT, Locale.getDefault())
                        else -> date.year.toString()
                    }
                )
            }.toMutableList()

            for (transaction in transactions) {
                val transactionDay = transaction.date.atZone(zone).toLocalDate()
                val index = buckets.indexOfFirst { bucket ->
                    when (component) {
                        ChronoUnit.DAYS -> bucket.date == transactionDay
                        ChronoUnit.MONTHS ->
                            bucket.date.year == transactionDay.year &&
                                bucket.date.month == transactionDay.month
                        else -> bucket.date.year == transactionDay.year
                    }
                }
                if (index < 0) continue
                val bucket = buckets[index]
                buckets[index] = when (transaction.kind) {
                    TransactionKind.INCOME -> bucket.copy(income = bucket.income + abs(transaction.amount))
                    TransactionKind.EXPENSE -> bucket.copy(expense = bucket.expense + abs(transaction.amount))
                    TransactionKind.TRANSFER -> bucket
                }
            }
            return buckets
        }
    }
}

/** Port of `StartViewAction`. */
sealed interface StartAction : MviAction {
    data object Appeared : StartAction
    data object Reload : StartAction
    data class QueryChanged(val query: String) : StartAction
    data class RangeChanged(val range: ChartRange) : StartAction

    /** limits the operations to one account, `null` shows every account */
    data class AccountFilterChanged(val accountId: String?) : StartAction

    /** limits the operations to one member, `null` shows everyone */
    data class UserFilterChanged(val userId: String?) : StartAction

    /** replaces the range buttons with a custom period, `null` drops it */
    data class DateFilterChanged(val start: LocalDate?, val end: LocalDate?) : StartAction

    /** drops every chosen filter at once */
    data object ResetFilters : StartAction
    data class TransactionTapped(val transaction: FinanceTransaction) : StartAction
    data object CreateTransactionTapped : StartAction
}

/** Port of the `StartCoordinator` methods. */
sealed interface StartEffect : MviEffect {
    data class OpenEditor(val context: TransactionEditorContext) : StartEffect
}

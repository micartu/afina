package com.bearmoni.afina.ui.start

import com.bearmoni.afina.R
import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.TransactionKind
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
    val isLoading: Boolean = true,
    val allTransactions: List<FinanceTransaction> = emptyList(),
    val accountsById: Map<String, FinanceAccount> = emptyMap(),
    /**
     * Reference day of the selected window: the store sets it when the screen
     * appears so the diagram and the list always agree.
     */
    val referenceDate: LocalDate = LocalDate.now()
) : MviState {

    val filteredByRange: List<FinanceTransaction>
        get() {
            // a half open window: the last day belongs to the range as well
            val interval = range.interval(referenceDate)
            return allTransactions.filter { it.date >= interval.start && it.date <= interval.endInclusive }
        }

    val visibleTransactions: List<FinanceTransaction>
        get() = filteredByRange.filter { it.matches(query) }

    val buckets: List<FlowBucket>
        get() = makeBuckets(filteredByRange, range, referenceDate)

    val totalIncome: Double
        get() = filteredByRange.filter { it.kind.isIncome }.sumOf { abs(it.amount) }

    val totalExpense: Double
        get() = filteredByRange.filter { it.kind.isExpense }.sumOf { abs(it.amount) }

    val net: Double get() = totalIncome - totalExpense

    fun accountName(transaction: FinanceTransaction): String? =
        accountsById[transaction.accountId]?.name

    val currencyCode: String
        get() = accountsById.values.firstOrNull()?.currency ?: "EUR"

    companion object {
        val initial = StartState()

        /** groups the records into the buckets of the selected range */
        fun makeBuckets(
            transactions: List<FinanceTransaction>,
            range: ChartRange,
            now: LocalDate = LocalDate.now(),
            zone: ZoneId = ZoneId.systemDefault()
        ): List<FlowBucket> {
            val interval = range.interval(now)
            val component = range.bucket

            // all buckets of the interval, so empty days stay visible
            val keys = mutableListOf<LocalDate>()
            var cursor = interval.start.atZone(zone).toLocalDate()
            val last = interval.endInclusive.atZone(zone).toLocalDate()
            while (!cursor.isAfter(last)) {
                keys.add(cursor)
                cursor = if (component == ChronoUnit.DAYS) cursor.plusDays(1) else cursor.plusMonths(1)
            }

            val buckets = keys.map { date ->
                FlowBucket(
                    id = date.toString(),
                    date = date,
                    title = if (component == ChronoUnit.DAYS) {
                        date.dayOfMonth.toString()
                    } else {
                        date.month.getDisplayName(TextStyle.SHORT, Locale.getDefault())
                    }
                )
            }.toMutableList()

            for (transaction in transactions) {
                val transactionDay = transaction.date.atZone(zone).toLocalDate()
                val index = buckets.indexOfFirst { bucket ->
                    if (component == ChronoUnit.DAYS) {
                        bucket.date == transactionDay
                    } else {
                        bucket.date.year == transactionDay.year && bucket.date.month == transactionDay.month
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
    data class TransactionTapped(val transaction: FinanceTransaction) : StartAction
    data object CreateTransactionTapped : StartAction
}

/** Port of the `StartCoordinator` methods. */
sealed interface StartEffect : MviEffect {
    data class OpenEditor(val context: TransactionEditorContext) : StartEffect
}

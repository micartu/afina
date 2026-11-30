package com.bearmoni.afina.ui.reports

import com.bearmoni.afina.R
import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.ui.common.Strings
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs

/**
 * One of the dimensions the operations can be grouped by (`ReportGrouping`).
 * The order of the entries is the order of the levels of the list: categories
 * first, then users, then accounts.
 */
enum class ReportGrouping(val titleRes: Int) {
    CATEGORY(R.string.reports_grouping_category),
    USER(R.string.reports_grouping_user),
    ACCOUNT(R.string.reports_grouping_account);

    companion object {
        /** every dimension is on: the screen opens on the full report */
        val defaultSelection: Set<ReportGrouping> = entries.toSet()

        /** the levels of the list, in the order they are nested */
        fun ordered(selection: Set<ReportGrouping>): List<ReportGrouping> =
            entries.filter { it in selection }
    }
}

/**
 * The period of the report (`ReportPeriod`).
 *
 * [LAST_MONTH] is the default: the first day of the current month through
 * today, which is what the report opens on.
 */
enum class ReportPeriod(val titleRes: Int) {
    LAST_MONTH(R.string.range_last_month),
    PREVIOUS_MONTH(R.string.reports_period_previous_month),
    LAST_THREE_MONTHS(R.string.range_last_three_months),
    CURRENT_YEAR(R.string.range_current_year),
    PREVIOUS_YEAR(R.string.reports_period_previous_year);

    /** the interval the operations are filtered by */
    fun interval(now: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()): ClosedRange<Instant> {
        val today = today(now, zone)
        return when (this) {
            LAST_MONTH -> startOf(now.withDayOfMonth(1), zone)..today
            PREVIOUS_MONTH -> startOf(now.withDayOfMonth(1).minusMonths(1), zone)..
                today(now.withDayOfMonth(1).minusDays(1), zone)
            LAST_THREE_MONTHS -> startOf(now.withDayOfMonth(1).minusMonths(2), zone)..today
            CURRENT_YEAR -> startOf(now.withDayOfYear(1), zone)..today
            PREVIOUS_YEAR -> startOf(now.withDayOfYear(1).minusYears(1), zone)..
                today(LocalDate.of(now.year - 1, 12, 31), zone)
        }
    }

    private fun startOf(date: LocalDate, zone: ZoneId): Instant =
        date.atStartOfDay(zone).toInstant()

    /** the last nanosecond of the day, so today's operations are included */
    private fun today(date: LocalDate, zone: ZoneId): Instant =
        date.plusDays(1).atStartOfDay(zone).toInstant().minusNanos(1)
}

/** One line of the report: a group header or an operation (`ReportRow`). */
sealed interface ReportRow {
    val key: String

    data class Group(
        val path: String,
        val depth: Int,
        val grouping: ReportGrouping,
        val title: String,
        /** the signed sum of the operations of the group */
        val total: Double,
        val count: Int
    ) : ReportRow {
        override val key: String get() = "g:$path"
    }

    data class Operation(
        val transaction: FinanceTransaction,
        val depth: Int
    ) : ReportRow {
        override val key: String get() = "o:${transaction.id}"
    }
}

/** Port of `ReportsViewState`. */
data class ReportsState(
    val isLoading: Boolean = true,
    val period: ReportPeriod = ReportPeriod.LAST_MONTH,
    val grouping: Set<ReportGrouping> = ReportGrouping.defaultSelection,
    /** the member the report is limited to, `null` shows everyone */
    val userFilter: String? = null,
    /** the members the filter offers, sorted by name */
    val members: List<FinanceUser> = emptyList(),
    val rows: List<ReportRow> = emptyList(),
    val operations: Int = 0,
    /** the signed sum of the shown operations */
    val total: Double = 0.0,
    val income: Double = 0.0,
    val expense: Double = 0.0,
    val currency: String = "",
    /** the resolved period, so the buttons never hide which days are shown */
    val periodText: String = ""
) : MviState

/** Port of `ReportsViewAction`. */
sealed interface ReportsAction : MviAction {
    data object Appeared : ReportsAction
    data object Reload : ReportsAction
    data class SelectPeriod(val period: ReportPeriod) : ReportsAction
    data class ToggleGrouping(val grouping: ReportGrouping) : ReportsAction

    /** limits the report to one member, `null` shows everyone */
    data class SelectUser(val id: String?) : ReportsAction
}

/** the reports screen has no flow of its own */
sealed interface ReportsEffect : MviEffect

/**
 * Turns the cached records into the lines of the report (`ReportsBuilder`).
 *
 * It is a plain function of its inputs so the numbering, the order and the
 * sums are easy to check.
 */
object ReportsBuilder {

    fun rows(
        transactions: List<FinanceTransaction>,
        users: List<FinanceUser>,
        accounts: List<FinanceAccount>,
        categories: List<FinanceCategory>,
        grouping: Set<ReportGrouping>,
        interval: ClosedRange<Instant>,
        strings: Strings,
        userFilter: String? = null
    ): List<ReportRow> {
        val levels = ReportGrouping.ordered(grouping)
        val filtered = shown(transactions, interval, userFilter)
        if (filtered.isEmpty()) return emptyList()

        val names = ResolvedNames(users, accounts, categories, strings)
        if (levels.isEmpty()) {
            return filtered.sortedWith(newestFirst).map { ReportRow.Operation(it, depth = 0) }
        }

        val rows = mutableListOf<ReportRow>()
        append(filtered, levels, depth = 0, path = emptyList(), names = names, rows = rows)
        return rows
    }

    /**
     * The operations the report is made of: the period and the member filter.
     *
     * The screen shows the sums of exactly these records, so the two cannot
     * drift apart.
     */
    fun shown(
        transactions: List<FinanceTransaction>,
        interval: ClosedRange<Instant>,
        userFilter: String?
    ): List<FinanceTransaction> = transactions.filter { transaction ->
        transaction.date in interval && (userFilter == null || transaction.actorUserId == userFilter)
    }

    private fun append(
        transactions: List<FinanceTransaction>,
        levels: List<ReportGrouping>,
        depth: Int,
        path: List<String>,
        names: ResolvedNames,
        rows: MutableList<ReportRow>
    ) {
        val dimension = levels.firstOrNull()
        if (dimension == null) {
            rows += transactions.sortedWith(newestFirst).map { ReportRow.Operation(it, depth) }
            return
        }

        val buckets = transactions.groupBy { names.key(it, dimension) }
        val sorted = buckets
            .map { (key, value) ->
                Bucket(
                    key = key,
                    title = names.title(key, dimension),
                    total = value.sumOf { it.amount },
                    items = value
                )
            }
            .sortedWith(
                compareByDescending<Bucket> { abs(it.total) }
                    .thenBy { it.title.lowercase() }
            )

        for (bucket in sorted) {
            val groupPath = path + bucket.key
            rows += ReportRow.Group(
                path = groupPath.joinToString("/"),
                depth = depth,
                grouping = dimension,
                title = bucket.title,
                total = bucket.total,
                count = bucket.items.size
            )
            append(bucket.items, levels.drop(1), depth + 1, groupPath, names, rows)
        }
    }

    private data class Bucket(
        val key: String,
        val title: String,
        val total: Double,
        val items: List<FinanceTransaction>
    )

    private val newestFirst: Comparator<FinanceTransaction> =
        compareByDescending<FinanceTransaction> { it.date }.thenBy { it.details.lowercase() }

    /** the display names of the grouped records, resolved once per report */
    private class ResolvedNames(
        users: List<FinanceUser>,
        accounts: List<FinanceAccount>,
        categories: List<FinanceCategory>,
        private val strings: Strings
    ) {
        private val userNames = users.associate { it.id to it.displayName }
        private val accountNames = accounts.associate { it.id to it.name }
        private val categoryNames = categories.associate { it.id to it.name }

        /** a stable key of the bucket the operation falls into */
        fun key(transaction: FinanceTransaction, dimension: ReportGrouping): String = when (dimension) {
            ReportGrouping.CATEGORY -> transaction.categoryId ?: NONE
            ReportGrouping.USER -> transaction.actorUserId ?: NONE
            ReportGrouping.ACCOUNT -> transaction.accountId
        }

        fun title(key: String, dimension: ReportGrouping): String {
            if (key == NONE) {
                return when (dimension) {
                    ReportGrouping.CATEGORY -> strings.get(R.string.reports_no_category)
                    ReportGrouping.USER -> strings.get(R.string.reports_no_user)
                    ReportGrouping.ACCOUNT -> strings.get(R.string.reports_no_account)
                }
            }
            return when (dimension) {
                ReportGrouping.CATEGORY -> categoryNames[key] ?: strings.get(R.string.reports_unknown_category)
                ReportGrouping.USER -> userNames[key] ?: strings.get(R.string.reports_unknown_user)
                ReportGrouping.ACCOUNT -> accountNames[key] ?: strings.get(R.string.reports_unknown_account)
            }
        }

        private companion object {
            /** the key of the records that carry no value for the dimension */
            const val NONE = "none"
        }
    }
}

/** the signed sum, the income and the expense of the operations */
data class ReportSums(val total: Double, val income: Double, val expense: Double)

fun List<FinanceTransaction>.reportSums(): ReportSums {
    var total = 0.0
    var income = 0.0
    var expense = 0.0
    for (transaction in this) {
        total += transaction.amount
        when (transaction.kind) {
            com.bearmoni.afina.data.model.TransactionKind.INCOME -> income += transaction.amount
            com.bearmoni.afina.data.model.TransactionKind.EXPENSE -> expense += transaction.amount
            com.bearmoni.afina.data.model.TransactionKind.TRANSFER -> Unit
        }
    }
    return ReportSums(total, income, expense)
}

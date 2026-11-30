package com.bearmoni.afina.ui.reports

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.ui.common.Strings
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.CoroutineScope

/**
 * Port of `ReportsViewStore`.
 *
 * The records are read from the cache once; switching the period or the
 * grouping only rebuilds the list, so the screen reacts without a round trip.
 */
class ReportsStore(
    private val cache: FinanceCache,
    private val strings: Strings,
    scope: CoroutineScope
) : MviStore<ReportsState, ReportsAction, ReportsEffect>(ReportsState(), scope) {

    private var transactions: List<FinanceTransaction> = emptyList()
    private var users: List<FinanceUser> = emptyList()
    private var accounts: List<FinanceAccount> = emptyList()
    private var categories: List<FinanceCategory> = emptyList()

    override suspend fun reduce(action: ReportsAction) {
        when (action) {
            ReportsAction.Appeared, ReportsAction.Reload -> reload()

            is ReportsAction.SelectPeriod -> {
                setState { it.copy(period = action.period) }
                rebuild()
            }

            is ReportsAction.SelectUser -> {
                setState { it.copy(userFilter = action.id) }
                rebuild()
            }

            is ReportsAction.ToggleGrouping -> {
                val grouping = currentState.grouping
                val next = if (action.grouping in grouping) {
                    grouping - action.grouping
                } else {
                    grouping + action.grouping
                }
                setState { it.copy(grouping = next) }
                rebuild()
            }
        }
    }

    private suspend fun reload() {
        transactions = cache.loadTransactions()
        users = cache.loadUsers()
        accounts = cache.loadAccounts()
        categories = cache.loadCategories()
        // the members are offered by name, not in the cache order
        setState {
            it.copy(
                isLoading = false,
                members = users.sortedBy { user -> user.displayName.lowercase() }
            )
        }
        rebuild()
    }

    private fun rebuild() {
        val state = currentState
        val interval = state.period.interval()
        val shown = ReportsBuilder.shown(transactions, interval, state.userFilter)
        val sums = shown.reportSums()
        val formatter = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)

        setState {
            it.copy(
                rows = ReportsBuilder.rows(
                    transactions = transactions,
                    users = users,
                    accounts = accounts,
                    categories = categories,
                    grouping = state.grouping,
                    interval = interval,
                    strings = strings,
                    userFilter = state.userFilter
                ),
                operations = shown.size,
                total = sums.total,
                income = sums.income,
                expense = sums.expense,
                currency = currency(shown),
                periodText = formatter.format(LocalDate.ofInstant(interval.start, java.time.ZoneId.systemDefault())) +
                    " – " +
                    formatter.format(LocalDate.ofInstant(interval.endInclusive, java.time.ZoneId.systemDefault()))
            )
        }
    }

    /** the currency of the accounts the shown operations belong to */
    private fun currency(shown: List<FinanceTransaction>): String {
        val byId = accounts.associate { it.id to it.currency }
        shown.firstNotNullOfOrNull { byId[it.accountId] }?.let { return it }
        return accounts.firstOrNull()?.currency ?: ""
    }
}

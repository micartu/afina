package com.bearmoni.afina.ui.statistics

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.remote.ApiDates
import com.bearmoni.afina.ui.common.SettingsSection
import com.bearmoni.afina.ui.common.ValueRow

/** Port of `StatisticsView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StatisticsScreen(
    viewModel: StatisticsViewModel,
    onEffect: (StatisticsEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { handler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(StatisticsAction.Appeared)
    }

    Scaffold(
        topBar = { TopAppBar(title = { Text(stringResource(R.string.statistics_title)) }) }
    ) { padding ->
        if (state.isLoading) {
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
            return@Scaffold
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            SettingsSection(stringResource(R.string.statistics_operations)) {
                ValueRow(stringResource(R.string.statistics_total), state.statistics.totalTransactions.toString())
                ValueRow(stringResource(R.string.account_income), state.statistics.incomeTransactions.toString())
                ValueRow(stringResource(R.string.account_expenses), state.statistics.expenseTransactions.toString())
                ValueRow(stringResource(R.string.statistics_transfers), state.statistics.transferTransactions.toString())
                ValueRow(stringResource(R.string.statistics_total_income), state.statistics.totalIncome)
                ValueRow(stringResource(R.string.statistics_total_expense), state.statistics.totalExpense)
                ValueRow(stringResource(R.string.statistics_total_net_sum), state.statistics.totalNetSum)
                state.statistics.firstDate?.let {
                    ValueRow(stringResource(R.string.statistics_oldest), ApiDates.shortDate(it))
                }
                state.statistics.lastDate?.let {
                    ValueRow(stringResource(R.string.statistics_newest), ApiDates.shortDate(it))
                }
            }

            SettingsSection(stringResource(R.string.statistics_local_cache)) {
                ValueRow(stringResource(R.string.statistics_accounts), state.statistics.accounts.toString())
                ValueRow(stringResource(R.string.statistics_waiting_for_sync), state.statistics.pending.toString())
            }
        }
    }
}

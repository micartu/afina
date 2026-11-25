package com.bearmoni.afina.ui.statistics

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Logout
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.data.remote.ApiDates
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
        topBar = { TopAppBar(title = { Text("Statistics") }) }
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
            Section("Operations") {
                ValueRow("Total", state.statistics.totalTransactions.toString())
                ValueRow("Income", state.statistics.incomeTransactions.toString())
                ValueRow("Expenses", state.statistics.expenseTransactions.toString())
                ValueRow("Transfers", state.statistics.transferTransactions.toString())
                ValueRow("Total Income", state.statistics.totalIncome)
                ValueRow("Total Expense", state.statistics.totalExpense)
                ValueRow("Total Net Sum", state.statistics.totalNetSum)
                state.statistics.firstDate?.let { ValueRow("Oldest", ApiDates.shortDate(it)) }
                state.statistics.lastDate?.let { ValueRow("Newest", ApiDates.shortDate(it)) }
            }

            Section("Local cache") {
                ValueRow("Accounts", state.statistics.accounts.toString())
                ValueRow("Waiting for sync", state.statistics.pending.toString())
            }

            Section("Cloud") {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("statistics.syncToggle"),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Synchronize with the server", style = MaterialTheme.typography.bodyMedium)
                        Text(
                            "The app works offline; only the sync here needs a connection.",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    Switch(
                        checked = state.syncEnabled,
                        onCheckedChange = { viewModel.send(StatisticsAction.SyncToggled(it)) }
                    )
                }

                Spacer(Modifier.height(4.dp))
                ValueRow(
                    "Last sync",
                    state.lastSyncAt?.let { ApiDates.friendlyDate(it) } ?: "never"
                )

                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = { viewModel.send(StatisticsAction.SyncNowTapped) },
                    enabled = state.canSync,
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("statistics.syncNow")
                ) {
                    if (state.isSyncing) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp),
                            strokeWidth = 2.dp,
                            color = MaterialTheme.colorScheme.onPrimary
                        )
                        Spacer(Modifier.height(0.dp))
                    }
                    Text(if (state.isSyncing) "Synchronizing…" else "Sync now")
                }

                state.syncMessage?.let { message ->
                    Text(
                        message,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.testTag("statistics.syncMessage")
                    )
                }

                if (!state.syncEnabled) {
                    Text(
                        "Enable the switch to synchronize.",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }

            // Port of the "Sign out" section of `StatisticsView`.
            OutlinedButton(
                onClick = { viewModel.send(StatisticsAction.LogoutTapped) },
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("statistics.logout")
            ) {
                Icon(
                    Icons.AutoMirrored.Filled.Logout,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.error
                )
                Spacer(Modifier.size(8.dp))
                Text("Sign out", color = MaterialTheme.colorScheme.error)
            }
        }
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.4f),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                title,
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary
            )
            content()
        }
    }
}

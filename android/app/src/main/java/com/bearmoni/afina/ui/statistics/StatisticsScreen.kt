package com.bearmoni.afina.ui.statistics

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.local.LanguagePreferences
import com.bearmoni.afina.data.remote.ApiDates
import com.bearmoni.afina.ui.common.ValueRow

/** Port of `StatisticsView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StatisticsScreen(
    viewModel: StatisticsViewModel,
    language: LanguagePreferences,
    onEffect: (StatisticsEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)
    val activity = LocalContext.current.findActivity()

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
            Section(stringResource(R.string.statistics_operations)) {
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

            Section(stringResource(R.string.statistics_local_cache)) {
                ValueRow(stringResource(R.string.statistics_accounts), state.statistics.accounts.toString())
                ValueRow(stringResource(R.string.statistics_waiting_for_sync), state.statistics.pending.toString())
            }

            Section(stringResource(R.string.statistics_cloud)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("statistics.syncToggle"),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            stringResource(R.string.statistics_sync_with_server),
                            style = MaterialTheme.typography.bodyMedium
                        )
                        Text(
                            stringResource(R.string.statistics_sync_hint),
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
                    stringResource(R.string.statistics_last_sync),
                    state.lastSyncAt?.let { ApiDates.friendlyDate(it) }
                        ?: stringResource(R.string.statistics_never)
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
                    Text(
                        stringResource(
                            if (state.isSyncing) R.string.statistics_syncing else R.string.statistics_sync_now
                        )
                    )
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
                        stringResource(R.string.statistics_sync_disabled_hint),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }

            Section(stringResource(R.string.statistics_language)) {
                LanguagePicker(
                    selected = language.languageTag,
                    onSelect = { tag ->
                        language.languageTag = tag
                        // the pick lives in `attachBaseContext`, so the activity
                        // has to be recreated for the new resources to resolve
                        activity?.recreate()
                    }
                )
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
                Text(stringResource(R.string.statistics_sign_out), color = MaterialTheme.colorScheme.error)
            }
        }
    }
}

/** the `Activity` behind a (possibly wrapped) context */
private fun Context.findActivity(): Activity? {
    var context = this
    while (context is ContextWrapper) {
        if (context is Activity) return context
        context = context.baseContext
    }
    return null
}

/**
 * The interface language picker of the Statistics tab, the counterpart of
 * `LanguagePicker` in `StatisticsView.swift`.
 *
 * Switching recreates the activity, which is why the screen shows the language
 * that is *stored*, not the one currently rendered.
 */
@Composable
private fun LanguagePicker(selected: String?, onSelect: (String?) -> Unit) {
    val options = listOf(
        null to stringResource(R.string.statistics_language_system),
        "en" to stringResource(R.string.statistics_language_en),
        "ru" to stringResource(R.string.statistics_language_ru)
    )
    // a tag such as "ru-RU" still selects the Russian row
    val current = selected?.substringBefore('-')?.takeIf { it.isNotBlank() }
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        for ((tag, label) in options) {
            val isSelected = tag == current
            val action: () -> Unit = { onSelect(tag) }
            if (isSelected) {
                Button(onClick = action, modifier = Modifier.weight(1f)) { Text(label) }
            } else {
                OutlinedButton(onClick = action, modifier = Modifier.weight(1f)) { Text(label) }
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

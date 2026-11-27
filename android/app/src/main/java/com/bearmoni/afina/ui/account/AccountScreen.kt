package com.bearmoni.afina.ui.account

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.model.titleRes
import com.bearmoni.afina.ui.common.Amounts
import com.bearmoni.afina.ui.common.ValueRow
import com.bearmoni.afina.ui.common.icon
import com.bearmoni.afina.ui.start.TransactionRow

/** Port of `AccountTransactionsView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AccountScreen(
    viewModel: AccountViewModel,
    onBack: () -> Unit,
    onEffect: (AccountEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { handler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(AccountAction.Appeared)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(state.account?.name ?: stringResource(R.string.account_title)) },
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("account.back")) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.common_back))
                    }
                },
                actions = {
                    IconButton(
                        onClick = { viewModel.send(AccountAction.EditAccountTapped) },
                        modifier = Modifier.testTag("account.edit")
                    ) {
                        Icon(Icons.Filled.Edit, contentDescription = stringResource(R.string.accounts_edit))
                    }
                    IconButton(
                        onClick = { viewModel.send(AccountAction.CreateTransactionTapped) },
                        modifier = Modifier.testTag("account.addTransaction")
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.start_new_operation))
                    }
                }
            )
        }
    ) { padding ->
        val account = state.account
        if (state.isLoading) {
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
            return@Scaffold
        }
        if (account == null) {
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                Text(stringResource(R.string.account_not_found), style = MaterialTheme.typography.bodyMedium)
            }
            return@Scaffold
        }

        LazyColumn(modifier = Modifier.fillMaxSize().padding(padding)) {
            item {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(16.dp)
                ) {
                    Text(
                        text = "${Amounts.format(state.balance)} ${state.currencyCode}",
                        style = MaterialTheme.typography.headlineSmall,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.testTag("account.balance")
                    )
                    Text(
                        text = "${stringResource(account.kind.titleRes)} · opening ${Amounts.format(account.initialBalance)}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    ValueRow(stringResource(R.string.statistics_income), "${Amounts.format(state.income)} ${state.currencyCode}")
                    ValueRow(stringResource(R.string.statistics_expenses), "${Amounts.format(state.expense)} ${state.currencyCode}")
                    // transfers are neither income nor an expense, but they move the balance,
                    // so they are shown to make the breakdown add up to the headline number
                    if (state.transfers != 0.0) {
                        ValueRow(stringResource(R.string.statistics_transfers), "${Amounts.format(state.transfers)} ${state.currencyCode}")
                    }
                }
                HorizontalDivider(color = MaterialTheme.colorScheme.surfaceVariant)
            }

            if (state.transactions.isEmpty()) {
                item {
                    Text(
                        stringResource(R.string.account_no_operations),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(16.dp)
                    )
                }
            }

            items(state.transactions, key = { it.id }) { transaction ->
                TransactionRow(
                    transaction = transaction,
                    accountName = null,
                    currencyCode = state.currencyCode,
                    modifier = Modifier
                        .clickable { viewModel.send(AccountAction.TransactionTapped(transaction)) }
                        .testTag("account.transaction.${transaction.id}")
                )
                HorizontalDivider(color = MaterialTheme.colorScheme.surfaceVariant)
            }
        }
    }
}

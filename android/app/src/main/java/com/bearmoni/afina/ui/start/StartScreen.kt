package com.bearmoni.afina.ui.start

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.FilterAlt
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.FilterAlt
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.titleRes
import com.bearmoni.afina.data.remote.ApiDates
import com.bearmoni.afina.ui.common.Amounts
import com.bearmoni.afina.ui.common.ExpenseRed
import com.bearmoni.afina.ui.common.IncomeGreen
import com.bearmoni.afina.ui.common.PendingOrange
import com.bearmoni.afina.ui.common.amountColor
import com.bearmoni.afina.ui.common.icon

/** Port of `StartView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StartScreen(
    viewModel: StartViewModel,
    onEffect: (StartEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val effectHandler by rememberUpdatedState(onEffect)
    var isFilterPresented by remember { mutableStateOf(false) }

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { effectHandler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(StartAction.Appeared)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.tab_start)) },
                navigationIcon = {
                    IconButton(
                        onClick = { isFilterPresented = true },
                        modifier = Modifier.testTag("start.filter")
                    ) {
                        Icon(
                            imageVector = if (state.filter.isActive) {
                                Icons.Filled.FilterAlt
                            } else {
                                Icons.Outlined.FilterAlt
                            },
                            contentDescription = stringResource(R.string.start_filter),
                            // a chosen filter is visible from the tint alone
                            tint = if (state.filter.isActive) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.onSurface
                            }
                        )
                    }
                },
                actions = {
                    IconButton(
                        onClick = { viewModel.send(StartAction.CreateTransactionTapped) },
                        modifier = Modifier.testTag("start.add")
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.start_new_operation))
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            StartHeader(
                state = state,
                onQuery = { viewModel.send(StartAction.QueryChanged(it)) },
                onRange = { viewModel.send(StartAction.RangeChanged(it)) }
            )

            if (state.isLoading) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
            } else {
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    item {
                        Text(
                            text = stringResource(R.string.start_operations),
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                        )
                    }
                    if (state.visibleTransactions.isEmpty()) {
                        item {
                            Text(
                                text = stringResource(R.string.start_no_operations),
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(16.dp)
                            )
                        }
                    }
                    items(state.visibleTransactions, key = { it.id }) { transaction ->
                        TransactionRow(
                            transaction = transaction,
                            accountName = state.accountName(transaction),
                            currencyCode = state.currencyCode,
                            modifier = Modifier
                                .clickable { viewModel.send(StartAction.TransactionTapped(transaction)) }
                                .testTag("start.transaction.${transaction.id}")
                        )
                        HorizontalDivider(color = MaterialTheme.colorScheme.surfaceVariant)
                    }
                }
            }
        }
    }

    if (isFilterPresented) {
        StartFilterSheet(
            state = state,
            onAccount = { viewModel.send(StartAction.AccountFilterChanged(it)) },
            onUser = { viewModel.send(StartAction.UserFilterChanged(it)) },
            onDates = { start, end -> viewModel.send(StartAction.DateFilterChanged(start, end)) },
            onReset = { viewModel.send(StartAction.ResetFilters) },
            onDismiss = { isFilterPresented = false }
        )
    }
}

@Composable
private fun StartHeader(
    state: StartState,
    onQuery: (String) -> Unit,
    onRange: (ChartRange) -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(MaterialTheme.colorScheme.surface)
            .padding(vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        SearchField(
            query = state.query,
            onQuery = onQuery,
            modifier = Modifier.padding(horizontal = 16.dp)
        )

        MoneyFlowChart(
            buckets = state.buckets,
            modifier = Modifier.padding(horizontal = 16.dp)
        )

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Total(R.string.start_income, state.totalIncome, state.currencyCode, IncomeGreen)
            Total(R.string.start_expenses, state.totalExpense, state.currencyCode, ExpenseRed)
            Total(R.string.start_net, state.net, state.currencyCode, MaterialTheme.colorScheme.onSurface)
            Spacer(Modifier.weight(1f))
        }

        RangePicker(selected = state.selectedRange, onSelect = onRange)
        HorizontalDivider(color = MaterialTheme.colorScheme.surfaceVariant)
    }
}

@Composable
private fun Total(titleRes: Int, value: Double, currency: String, color: Color) {
    Column {
        Text(
            stringResource(titleRes),
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Text(
            text = "${Amounts.format(value)} $currency",
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.SemiBold,
            color = color,
            maxLines = 1
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SearchField(query: String, onQuery: (String) -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
            .padding(horizontal = 10.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            Icons.Filled.Search,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(18.dp)
        )
        Spacer(Modifier.width(8.dp))
        Box(Modifier.weight(1f)) {
            if (query.isEmpty()) {
                Text(
                    stringResource(R.string.start_search),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            BasicTextField(
                value = query,
                onValueChange = onQuery,
                singleLine = true,
                textStyle = LocalTextStyle.current.copy(color = MaterialTheme.colorScheme.onSurface),
                keyboardOptions = KeyboardOptions(
                    capitalization = KeyboardCapitalization.None,
                    imeAction = ImeAction.Search
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("start.search")
            )
        }
        if (query.isNotEmpty()) {
            IconButton(onClick = { onQuery("") }, modifier = Modifier.size(24.dp)) {
                Icon(
                    Icons.Filled.Clear,
                    contentDescription = stringResource(R.string.common_clear),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(18.dp)
                )
            }
        }
    }
}

/** Port of `RangePicker`: no chip is highlighted while a custom period is chosen. */
@Composable
private fun RangePicker(selected: ChartRange?, onSelect: (ChartRange) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        for (range in ChartRange.entries) {
            val isSelected = range == selected
            Text(
                text = stringResource(range.titleRes),
                style = MaterialTheme.typography.labelMedium,
                color = if (isSelected) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(
                        if (isSelected) {
                            MaterialTheme.colorScheme.primary
                        } else {
                            MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.6f)
                        }
                    )
                    .clickable { onSelect(range) }
                    .padding(horizontal = 12.dp, vertical = 6.dp)
                    .testTag("start.range.${range.name}")
            )
        }
    }
}

/**
 * ~100dp tall bar diagram: income bars grow up (green), expenses grow down (red).
 * Port of `MoneyFlowChart`.
 */
@Composable
fun MoneyFlowChart(buckets: List<FlowBucket>, modifier: Modifier = Modifier) {
    val maxValue = remember(buckets) {
        maxOf(buckets.maxOfOrNull { it.income } ?: 0.0, buckets.maxOfOrNull { it.expense } ?: 0.0, 1.0)
    }
    Column(modifier = modifier.fillMaxWidth()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(100.dp)
                .testTag("start.chart")
        ) {
            val count = buckets.size.coerceAtLeast(1)
            val spacing = if (buckets.size > 20) 1.dp else 3.dp
            Column(modifier = Modifier.fillMaxSize()) {
                Row(
                    modifier = Modifier.fillMaxWidth().weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(spacing),
                    verticalAlignment = Alignment.Bottom
                ) {
                    for (bucket in buckets) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                                .padding(bottom = 0.dp),
                            contentAlignment = Alignment.BottomCenter
                        ) {
                            if (bucket.income > 0) {
                                Box(
                                    Modifier
                                        .fillMaxWidth()
                                        .fillMaxHeight(fractionOf(bucket.income, maxValue))
                                        .clip(RoundedCornerShape(topStart = 2.dp, topEnd = 2.dp))
                                        .background(IncomeGreen)
                                )
                            }
                        }
                    }
                }
                HorizontalDivider(color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.25f))
                Row(
                    modifier = Modifier.fillMaxWidth().weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(spacing),
                    verticalAlignment = Alignment.Top
                ) {
                    for (bucket in buckets) {
                        Box(
                            modifier = Modifier.weight(1f).fillMaxHeight(),
                            contentAlignment = Alignment.TopCenter
                        ) {
                            if (bucket.expense > 0) {
                                Box(
                                    Modifier
                                        .fillMaxWidth()
                                        .fillMaxHeight(fractionOf(bucket.expense, maxValue))
                                        .clip(RoundedCornerShape(bottomStart = 2.dp, bottomEnd = 2.dp))
                                        .background(ExpenseRed)
                                )
                            }
                        }
                    }
                }
            }
            if (count == 0) {
                Text(
                    stringResource(R.string.common_no_data),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.align(Alignment.Center)
                )
            }
        }

        Row(modifier = Modifier.fillMaxWidth()) {
            for (label in axisTitles(buckets)) {
                Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    Text(
                        label,
                        style = MaterialTheme.typography.labelSmall.copy(fontSize = MaterialTheme.typography.labelSmall.fontSize * 0.85f),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

private fun fractionOf(value: Double, maxValue: Double): Float =
    (value / maxValue).coerceIn(0.0, 1.0).toFloat().coerceAtLeast(0.02f)

/** only a handful of labels fit under the bars */
private fun axisTitles(buckets: List<FlowBucket>): List<String> {
    if (buckets.isEmpty()) return emptyList()
    val maxLabels = 6
    val step = (buckets.size / maxLabels).coerceAtLeast(1)
    return buckets.filterIndexed { index, _ -> index % step == 0 }.map { it.title }
}

/** Port of `TransactionRowView`. */
@Composable
fun TransactionRow(
    transaction: FinanceTransaction,
    accountName: String?,
    currencyCode: String,
    modifier: Modifier = Modifier
) {
    val color = transaction.kind.amountColor()
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Box(
            modifier = Modifier
                .size(32.dp)
                .clip(CircleShape)
                .background(color.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(transaction.kind.icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        }

        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = transaction.details.ifEmpty { stringResource(transaction.kind.titleRes) },
                style = MaterialTheme.typography.bodyMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = buildString {
                    append(ApiDates.friendlyDate(transaction.date))
                    if (accountName != null) append(" · ").append(accountName)
                },
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        Column(horizontalAlignment = Alignment.End) {
            Text(
                text = Amounts.signed(transaction.amount, currencyCode),
                style = MaterialTheme.typography.bodyMedium,
                color = color
            )
            if (transaction.isDirty) {
                Text(
                    stringResource(R.string.common_not_synced),
                    style = MaterialTheme.typography.labelSmall,
                    color = PendingOrange
                )
            }
        }
    }
}

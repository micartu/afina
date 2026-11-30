package com.bearmoni.afina.ui.reports

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Category
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.People
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.ui.common.Amounts
import com.bearmoni.afina.ui.common.EmptyState
import com.bearmoni.afina.ui.common.ExpenseRed
import com.bearmoni.afina.ui.common.IncomeGreen
import com.bearmoni.afina.ui.common.SettingsSection
import com.bearmoni.afina.ui.common.amountColor
import com.bearmoni.afina.ui.common.icon
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** the icon of a grouping dimension (`ReportGrouping.symbolName`) */
private val ReportGrouping.icon: ImageVector
    get() = when (this) {
        ReportGrouping.CATEGORY -> Icons.Filled.Category
        ReportGrouping.USER -> Icons.Filled.Person
        ReportGrouping.ACCOUNT -> Icons.Filled.AccountBalanceWallet
    }

/**
 * Port of `ReportsView`.
 *
 * The grouping and the period stay at the top, the grouped operations follow
 * below: the two controls decide what the list shows, so the order of the
 * screen is the order of the decisions.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReportsScreen(
    viewModel: ReportsViewModel,
    onBack: () -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()

    // the reports are a destination of the statistics tab, so the system back
    // returns to the tab instead of leaving the app
    BackHandler(onBack = onBack)

    LaunchedEffect(Unit) {
        viewModel.send(ReportsAction.Appeared)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.reports_title)) },
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("reports.back")) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.common_back)
                        )
                    }
                }
            )
        }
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
            PeriodSection(state = state) { viewModel.send(ReportsAction.SelectPeriod(it)) }
            UserSection(state = state) { viewModel.send(ReportsAction.SelectUser(it)) }
            GroupingSection(state = state) { viewModel.send(ReportsAction.ToggleGrouping(it)) }
            ReportSection(state)
        }
    }
}

@Composable
private fun PeriodSection(state: ReportsState, onSelect: (ReportPeriod) -> Unit) {
    SettingsSection(stringResource(R.string.reports_period)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            for (period in ReportPeriod.entries) {
                val isSelected = period == state.period
                Text(
                    text = stringResource(period.titleRes),
                    style = MaterialTheme.typography.labelMedium,
                    color = if (isSelected) {
                        MaterialTheme.colorScheme.onPrimary
                    } else {
                        MaterialTheme.colorScheme.onSurface
                    },
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(
                            if (isSelected) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.surfaceVariant
                            }
                        )
                        .clickable { onSelect(period) }
                        .padding(horizontal = 12.dp, vertical = 6.dp)
                        .testTag("reports.period.${period.name}")
                )
            }
        }
        Text(
            text = state.periodText,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

/**
 * The member filter: one row that opens a menu of "all members" and the members.
 *
 * The report opens on everyone, so the row shows a name: the chosen member
 * limits the whole report, it does not change the grouping.
 */
@Composable
private fun UserSection(state: ReportsState, onSelect: (String?) -> Unit) {
    SettingsSection(stringResource(R.string.reports_user)) {
        var expanded by remember { mutableStateOf(false) }
        val chosen = state.members.firstOrNull { it.id == state.userFilter }?.displayName
            ?: stringResource(R.string.reports_user_everyone)

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(MaterialTheme.shapes.small)
                .clickable { expanded = true }
                .testTag("reports.user")
                .padding(vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Icon(Icons.Filled.People, contentDescription = null)
            Text(
                text = stringResource(R.string.reports_user),
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.weight(1f)
            )
            Text(text = chosen, style = MaterialTheme.typography.bodyMedium)
            Icon(Icons.Filled.ArrowDropDown, contentDescription = null)
            DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.reports_user_everyone)) },
                    onClick = {
                        expanded = false
                        onSelect(null)
                    },
                    modifier = Modifier.testTag("reports.user.everyone")
                )
                for (member in state.members) {
                    DropdownMenuItem(
                        text = { Text(member.displayName) },
                        onClick = {
                            expanded = false
                            onSelect(member.id)
                        },
                        modifier = Modifier.testTag("reports.user.${member.id}")
                    )
                }
            }
        }
        Text(
            text = stringResource(R.string.reports_user_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GroupingSection(state: ReportsState, onToggle: (ReportGrouping) -> Unit) {
    SettingsSection(stringResource(R.string.reports_grouping)) {
        for (grouping in ReportGrouping.entries) {
            val isOn = grouping in state.grouping
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(MaterialTheme.shapes.small)
                    .clickable { onToggle(grouping) }
                    .testTag("reports.grouping.${grouping.name}")
                    .padding(vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Icon(grouping.icon, contentDescription = null)
                Text(
                    text = stringResource(grouping.titleRes),
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.weight(1f)
                )
                Icon(
                    imageVector = if (isOn) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked,
                    contentDescription = null,
                    tint = if (isOn) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline
                )
            }
        }
        Text(
            text = stringResource(R.string.reports_grouping_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun ReportSection(state: ReportsState) {
    SettingsSection(stringResource(R.string.reports_title)) {
        if (state.rows.isEmpty()) {
            EmptyState(
                title = stringResource(R.string.reports_empty_title),
                description = stringResource(R.string.reports_empty_hint),
                icon = Icons.Filled.BarChart,
                modifier = Modifier.padding(vertical = 16.dp)
            )
            return@SettingsSection
        }

        Text(
            text = stringResource(
                R.string.reports_summary_value,
                state.operations,
                amount(state.total, state.currency)
            ),
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.SemiBold
        )

        HorizontalDivider(modifier = Modifier.padding(vertical = 6.dp))
        for ((index, row) in state.rows.withIndex()) {
            if (index > 0) HorizontalDivider()
            when (row) {
                is ReportRow.Group -> GroupRow(row, state.currency)
                is ReportRow.Operation -> OperationRow(row, state.currency)
            }
        }
    }
}

@Composable
private fun GroupRow(row: ReportRow.Group, currency: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = (row.depth * 12).dp, top = 6.dp, bottom = 6.dp)
            .testTag("reports.group.${row.path}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(
            text = row.title,
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = if (row.depth == 0) FontWeight.SemiBold else FontWeight.Medium,
            modifier = Modifier.weight(1f)
        )
        Column(horizontalAlignment = Alignment.End) {
            Text(
                text = amount(row.total, currency),
                style = MaterialTheme.typography.bodySmall,
                fontWeight = FontWeight.Medium,
                color = if (row.total < 0) ExpenseRed else IncomeGreen
            )
            Text(
                text = row.count.toString(),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
    }
}

@Composable
private fun OperationRow(row: ReportRow.Operation, currency: String) {
    val transaction = row.transaction
    val locale = LocalConfiguration.current.locales[0]
    val formatter = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = (row.depth * 12).dp, top = 4.dp, bottom = 4.dp)
            .testTag("reports.operation.${transaction.id}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Icon(
            transaction.kind.icon,
            contentDescription = null,
            tint = transaction.kind.amountColor()
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = transaction.details.ifEmpty {
                    when (transaction.kind) {
                        TransactionKind.INCOME -> stringResource(R.string.account_income)
                        TransactionKind.EXPENSE -> stringResource(R.string.account_expenses)
                        TransactionKind.TRANSFER -> stringResource(R.string.statistics_transfers)
                    }
                },
                style = MaterialTheme.typography.bodyMedium,
                maxLines = 1
            )
            Text(
                text = formatter.format(
                    LocalDate.ofInstant(transaction.date, ZoneId.systemDefault())
                ),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Text(
            text = Amounts.signed(transaction.amount, currency),
            style = MaterialTheme.typography.bodyMedium,
            color = transaction.kind.amountColor()
        )
    }
}

private fun amount(value: Double, currency: String): String =
    if (currency.isEmpty()) Amounts.format(value) else Amounts.formatWithCurrency(value, currency)

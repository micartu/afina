package com.bearmoni.afina.ui.importing

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.remote.ApiDates
import com.bearmoni.afina.ui.common.Amounts
import com.bearmoni.afina.ui.common.SettingsSection
import com.bearmoni.afina.ui.common.ValueRow

/**
 * The operations of the statement, each with the category it is filed under.
 *
 * The categories the user picked in an earlier import of the same bank are
 * already applied, so a statement a user has imported before is a single
 * "Import" tap; anything new shows the bank's own bucket and waits for a pick.
 *
 * Port of `ImportReviewView.swift`.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ImportReviewScreen(
    viewModel: ImportViewModel,
    onEffect: (ImportEffect) -> Unit,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { handler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(ImportAction.Appeared)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.import_title)) },
                navigationIcon = {
                    IconButton(
                        onClick = { viewModel.send(ImportAction.CancelTapped) },
                        modifier = Modifier.testTag("import.cancel"),
                    ) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.common_cancel),
                        )
                    }
                },
                actions = {
                    TextButton(
                        onClick = { viewModel.send(ImportAction.ConfirmTapped) },
                        enabled = state.canImport,
                        modifier = Modifier.testTag("import.confirm"),
                    ) {
                        Text(
                            stringResource(
                                if (state.isImporting) R.string.import_importing else R.string.import_confirm,
                            ),
                        )
                    }
                },
            )
        },
    ) { padding ->
        LazyColumn(
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(padding),
            contentPadding =
                androidx.compose.foundation.layout
                    .PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item { Summary(state) }

            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        stringResource(R.string.import_operations),
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Spacer(Modifier.weight(1f))
                    Text("${state.rows.size}", style = MaterialTheme.typography.titleSmall)
                }
            }

            if (state.isLoading) {
                item {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                        Spacer(Modifier.width(8.dp))
                        Text(
                            stringResource(R.string.import_reading_categories),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            } else {
                items(state.rows, key = { it.id }) { row ->
                    ImportRowCell(row = row) { choice ->
                        viewModel.send(ImportAction.CategoryChanged(row.id, choice))
                    }
                }
            }

            item {
                Text(
                    stringResource(R.string.import_category_hint),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun Summary(state: ImportState) {
    SettingsSection(stringResource(R.string.import_summary)) {
        ValueRow(
            stringResource(R.string.import_account),
            state.accountName.ifEmpty { stringResource(R.string.import_account_unknown) },
        )
        ValueRow(stringResource(R.string.import_operations_found), "${state.rows.size}")
        AmountRow(
            stringResource(R.string.import_total_income),
            state.totalIncome,
            Color(0xFF2E7D32),
        )
        AmountRow(
            stringResource(R.string.import_total_expense),
            state.totalExpense,
            MaterialTheme.colorScheme.error,
        )

        if (state.rememberedCount > 0) {
            Spacer(Modifier.height(4.dp))
            Text(
                stringResource(
                    R.string.import_remembered_hint,
                    state.rememberedCount,
                    state.rows.size,
                ),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.testTag("import.rememberedHint"),
            )
        }
    }
}

@Composable
private fun AmountRow(
    title: String,
    amount: Double,
    color: Color,
) {
    Row(modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp)) {
        Text(title, style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.weight(1f))
        Text(
            Amounts.format(amount),
            style = MaterialTheme.typography.bodyMedium,
            color = color,
        )
    }
}

@Composable
private fun ImportRowCell(
    row: ImportRow,
    onPick: (com.bearmoni.afina.data.importing.ImportCategoryChoice) -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .testTag("import.row"),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        CategoryPicker(row, onPick)

        Column(Modifier.weight(1f)) {
            Text(
                row.descriptionText,
                style = MaterialTheme.typography.bodySmall,
                maxLines = 2,
            )
            Spacer(Modifier.height(3.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    ApiDates.friendlyDate(row.parsed.date),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                if (row.parsed.bankCategory.isNotEmpty()) {
                    Text(
                        "· " + row.parsed.bankCategory,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                    )
                }
            }
            row.parsed.balance?.let { balance ->
                Text(
                    stringResource(R.string.import_balance) + " " + Amounts.format(balance),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.outline,
                )
            }
        }

        Text(
            Amounts.format(row.parsed.amount),
            style = MaterialTheme.typography.bodySmall,
            color = if (row.parsed.amount >= 0) Color(0xFF2E7D32) else MaterialTheme.colorScheme.error,
        )
    }
}

/** the category of the row, on the left, as the statement's own column */
@Composable
private fun CategoryPicker(
    row: ImportRow,
    onPick: (com.bearmoni.afina.data.importing.ImportCategoryChoice) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }

    Box {
        Column(
            modifier =
                Modifier
                    .width(74.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .clickable { expanded = true }
                    .padding(vertical = 4.dp)
                    .testTag("import.row.category"),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Box(
                Modifier
                    .size(width = 26.dp, height = 4.dp)
                    .clip(RoundedCornerShape(2.dp))
                    .background(parseHexColor(row.choice.hexColor)),
            )
            Text(
                row.choice.name,
                style = MaterialTheme.typography.labelSmall,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            // the marker of a bucket the statement itself provides
            if (row.choice.isProviderBucket) {
                Text(
                    stringResource(R.string.import_category_marker),
                    fontSize = 8.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.outline,
                )
            }
        }

        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            for (option in row.options) {
                DropdownMenuItem(
                    text = {
                        Text(
                            if (option.id == row.choice.id) "✓ ${option.name}" else option.name,
                        )
                    },
                    onClick = {
                        expanded = false
                        onPick(option)
                    },
                )
            }
        }
    }
}

/** `#rrggbb`, the colour notation the API service stores */
internal fun parseHexColor(hex: String): Color {
    val text = hex.trim().removePrefix("#")
    val value = text.toLongOrNull(16) ?: return Color.Gray
    return when (text.length) {
        6 -> Color(0xFF000000 or value)
        8 -> Color(value)
        else -> Color.Gray
    }
}

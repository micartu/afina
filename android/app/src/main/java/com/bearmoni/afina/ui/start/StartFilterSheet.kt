package com.bearmoni.afina.ui.start

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.People
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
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
import com.bearmoni.afina.R
import com.bearmoni.afina.ui.common.SettingsSection
import com.bearmoni.afina.ui.common.icon
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * Port of `StartFilterView`: the sheet behind the filter button of the start
 * screen.
 *
 * Every choice is applied at once — the list, the totals and the diagram
 * behind the sheet follow the filters as they are tapped. Reset drops all of
 * them, so the screen returns to the period picked by the range buttons.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StartFilterSheet(
    state: StartState,
    onAccount: (String?) -> Unit,
    onUser: (String?) -> Unit,
    onDates: (LocalDate?, LocalDate?) -> Unit,
    onReset: () -> Unit,
    onDismiss: () -> Unit
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        modifier = Modifier.testTag("filter.sheet")
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            SheetHeader(
                canReset = state.filter.isActive,
                onReset = onReset,
                onDone = onDismiss
            )

            PeriodSection(state = state, onDates = onDates)
            AccountSection(state = state, onAccount = onAccount)
            MemberSection(state = state, onUser = onUser)
        }
    }
}

@Composable
private fun SheetHeader(canReset: Boolean, onReset: () -> Unit, onDone: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = stringResource(R.string.filter_title),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f)
        )
        TextButton(
            onClick = onReset,
            enabled = canReset,
            modifier = Modifier.testTag("filter.reset")
        ) {
            Text(stringResource(R.string.filter_reset))
        }
        TextButton(onClick = onDone, modifier = Modifier.testTag("filter.done")) {
            Text(stringResource(R.string.common_done))
        }
    }
}

// MARK: - period

@Composable
private fun PeriodSection(state: StartState, onDates: (LocalDate?, LocalDate?) -> Unit) {
    val filter = state.filter
    var pickingStart by remember { mutableStateOf(false) }
    var pickingEnd by remember { mutableStateOf(false) }

    SettingsSection(stringResource(R.string.filter_period)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    if (filter.isDateActive) {
                        onDates(null, null)
                    } else {
                        // switching the custom period on starts from the period
                        // the range buttons show now
                        val period = state.range.interval(state.referenceDate)
                        val first = period.start.atZone(ZoneId.systemDefault()).toLocalDate()
                        val last = period.endInclusive.atZone(ZoneId.systemDefault()).toLocalDate()
                        onDates(first, last)
                    }
                }
                .testTag("filter.period.custom"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Icon(Icons.Filled.CalendarMonth, contentDescription = null)
            Text(
                text = stringResource(R.string.filter_period_custom),
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.weight(1f)
            )
            Switch(checked = filter.isDateActive, onCheckedChange = null)
        }

        if (filter.isDateActive) {
            DateRow(
                title = stringResource(R.string.filter_period_from),
                date = filter.startDate,
                tag = "filter.period.from",
                onClick = { pickingStart = true }
            )
            DateRow(
                title = stringResource(R.string.filter_period_to),
                date = filter.endDate,
                tag = "filter.period.to",
                onClick = { pickingEnd = true }
            )
        }

        Text(
            text = stringResource(R.string.filter_period_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }

    if (pickingStart) {
        FilterDatePicker(
            initial = filter.startDate,
            onDismiss = { pickingStart = false }
        ) { date ->
            pickingStart = false
            onDates(date, filter.endDate)
        }
    }

    if (pickingEnd) {
        FilterDatePicker(
            initial = filter.endDate ?: filter.startDate,
            // the period cannot end before it starts
            minDate = filter.startDate,
            onDismiss = { pickingEnd = false }
        ) { date ->
            pickingEnd = false
            onDates(filter.startDate, date)
        }
    }
}

@Composable
private fun DateRow(title: String, date: LocalDate?, tag: String, onClick: () -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    val formatter = remember(locale) {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.small)
            .clickable(onClick = onClick)
            .testTag(tag)
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Icon(Icons.Filled.CalendarMonth, contentDescription = null)
        Text(title, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
        Text(
            text = date?.format(formatter) ?: "—",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FilterDatePicker(
    initial: LocalDate?,
    minDate: LocalDate? = null,
    onDismiss: () -> Unit,
    onPick: (LocalDate) -> Unit
) {
    val pickerState = rememberDatePickerState(
        initialSelectedDateMillis = initial?.toEpochDay()?.times(86_400_000L),
        selectableDates = remember(minDate) { EarliestDate(minDate) }
    )
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = {
                val millis = pickerState.selectedDateMillis
                if (millis != null) {
                    onPick(LocalDate.ofEpochDay(Math.floorDiv(millis, 86_400_000L)))
                } else {
                    onDismiss()
                }
            }) { Text(stringResource(R.string.common_ok)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        }
    ) {
        DatePicker(state = pickerState)
    }
}

/** keeps the days before [min] greyed out in the picker */
@OptIn(ExperimentalMaterial3Api::class)
private class EarliestDate(private val min: LocalDate?) : SelectableDates {
    override fun isSelectableDate(utcTimeMillis: Long): Boolean {
        val day = LocalDate.ofEpochDay(Math.floorDiv(utcTimeMillis, 86_400_000L))
        return min == null || !day.isBefore(min)
    }
}

// MARK: - account and member

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AccountSection(state: StartState, onAccount: (String?) -> Unit) {
    SettingsSection(stringResource(R.string.filter_account)) {
        FilterChipRow(
            chips = listOf(
                FilterChip(id = "", title = stringResource(R.string.filter_any_account), icon = Icons.Filled.AccountBalanceWallet)
            ) + state.accounts.map {
                FilterChip(id = it.id, title = it.name, icon = it.kind.icon)
            },
            selectedId = state.filter.accountId ?: "",
            accessibilityPrefix = "filter.account"
        ) { id -> onAccount(id.ifEmpty { null }) }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun MemberSection(state: StartState, onUser: (String?) -> Unit) {
    SettingsSection(stringResource(R.string.filter_member)) {
        FilterChipRow(
            chips = listOf(
                FilterChip(id = "", title = stringResource(R.string.filter_any_member), icon = Icons.Filled.People)
            ) + state.users.map {
                FilterChip(id = it.id, title = it.displayName, icon = Icons.Filled.Person)
            },
            selectedId = state.filter.userId ?: "",
            accessibilityPrefix = "filter.member"
        ) { id -> onUser(id.ifEmpty { null }) }

        Text(
            text = stringResource(R.string.filter_member_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

// MARK: - chips

/** One button of a filter group: the empty id is the "any" choice. */
private data class FilterChip(
    val id: String,
    val title: String,
    val icon: ImageVector
)

/**
 * A wrapped row of buttons where exactly one is on; tapping the chosen one
 * again drops the filter.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FilterChipRow(
    chips: List<FilterChip>,
    selectedId: String,
    accessibilityPrefix: String,
    onSelect: (String) -> Unit
) {
    FlowRow(
        modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        for (chip in chips) {
            val isOn = chip.id == selectedId
            Surface(
                shape = CircleShape,
                color = if (isOn) {
                    MaterialTheme.colorScheme.primary
                } else {
                    MaterialTheme.colorScheme.surfaceVariant
                },
                modifier = Modifier
                    // the "any" chip stays on, the others toggle off
                    .clickable {
                        onSelect(if (chip.id == selectedId && chip.id.isNotEmpty()) "" else chip.id)
                    }
                    .testTag("$accessibilityPrefix.${chip.id}")
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(
                        imageVector = chip.icon,
                        contentDescription = null,
                        tint = if (isOn) {
                            MaterialTheme.colorScheme.onPrimary
                        } else {
                            MaterialTheme.colorScheme.onSurface
                        },
                        modifier = Modifier.size(14.dp)
                    )
                    Text(
                        text = chip.title,
                        style = MaterialTheme.typography.labelMedium,
                        color = if (isOn) {
                            MaterialTheme.colorScheme.onPrimary
                        } else {
                            MaterialTheme.colorScheme.onSurface
                        },
                        maxLines = 1
                    )
                }
            }
        }
    }
}

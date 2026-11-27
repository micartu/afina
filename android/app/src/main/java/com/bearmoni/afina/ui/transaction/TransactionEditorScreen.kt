package com.bearmoni.afina.ui.transaction

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.model.titleRes
import com.bearmoni.afina.data.remote.ApiDates
import com.bearmoni.afina.ui.common.AvatarBadge
import com.bearmoni.afina.ui.common.icon
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** Port of `TransactionEditorView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TransactionEditorScreen(
    viewModel: TransactionEditorViewModel,
    onEffect: (TransactionEditorEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { handler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(TransactionEditorAction.Appeared)
    }

    var showDatePicker by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(if (state.isNew) R.string.operation_title_new else R.string.operation_title_edit)) },
                navigationIcon = {
                    TextButton(onClick = { handler(TransactionEditorEffect.Dismiss) }) {
                        Text(stringResource(R.string.common_cancel))
                    }
                },
                actions = {
                    if (!state.isNew) {
                        IconButton(
                            onClick = { confirmDelete = true },
                            modifier = Modifier.testTag("editor.delete")
                        ) {
                            Icon(Icons.Filled.Delete, contentDescription = stringResource(R.string.common_delete))
                        }
                    }
                    Button(
                        onClick = { viewModel.send(TransactionEditorAction.Save) },
                        enabled = state.canSave,
                        modifier = Modifier
                            .padding(end = 8.dp)
                            .testTag("editor.save")
                    ) {
                        if (state.isSaving) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(14.dp),
                                strokeWidth = 2.dp,
                                color = MaterialTheme.colorScheme.onPrimary
                            )
                            Spacer(Modifier.width(6.dp))
                        }
                        Text(stringResource(R.string.common_save))
                    }
                }
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .imePadding()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            KindPicker(
                kind = state.kind,
                onKind = { viewModel.send(TransactionEditorAction.KindChanged(it)) }
            )

            OutlinedTextField(
                value = state.amountText,
                onValueChange = { viewModel.send(TransactionEditorAction.AmountChanged(it)) },
                label = { Text(stringResource(R.string.operation_amount)) },
                suffix = { Text(state.currencyCode) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(
                    keyboardType = KeyboardType.Decimal,
                    imeAction = ImeAction.Next
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("editor.amount")
            )

            OutlinedTextField(
                value = state.details,
                onValueChange = { viewModel.send(TransactionEditorAction.DetailsChanged(it)) },
                label = { Text(stringResource(R.string.operation_description)) },
                singleLine = true,
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("editor.details")
            )

            DateField(date = ApiDates.shortDate(state.date)) { showDatePicker = true }

            AccountField(
                label = stringResource(R.string.operation_account),
                value = state.selectedAccount?.let { "${it.name} · ${stringResource(it.kind.titleRes)}" } ?: "—",
                testTag = "editor.account"
            ) { dismiss ->
                for (account in state.accounts) {
                    DropdownMenuItem(
                        text = { Text("${account.name} · ${account.currency}") },
                        leadingIcon = { Icon(account.kind.icon, contentDescription = null) },
                        onClick = {
                            dismiss()
                            viewModel.send(TransactionEditorAction.AccountChanged(account.id))
                        }
                    )
                }
            }

            if (state.kind == TransactionKind.TRANSFER) {
                AccountField(
                    label = stringResource(R.string.operation_target_account),
                    value = state.targetAccount?.let { "${it.name} · ${stringResource(it.kind.titleRes)}" } ?: "—",
                    testTag = "editor.targetAccount"
                ) { dismiss ->
                    if (state.transferCandidates.isEmpty()) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.operation_no_other_account)) },
                            onClick = {},
                            enabled = false
                        )
                    }
                    for (account in state.transferCandidates) {
                        DropdownMenuItem(
                            text = { Text("${account.name} · ${account.currency}") },
                            leadingIcon = { Icon(account.kind.icon, contentDescription = null) },
                            onClick = {
                                dismiss()
                                viewModel.send(TransactionEditorAction.TargetAccountChanged(account.id))
                            }
                        )
                    }
                }
                Text(
                    stringResource(R.string.operation_transfer_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            } else {
                AccountField(
                    label = stringResource(R.string.operation_who_paid),
                    value = state.users.firstOrNull { it.id == state.actorUserId }?.displayName ?: stringResource(R.string.operation_nobody),
                    testTag = "editor.actor"
                ) { dismiss ->
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.operation_nobody)) },
                        onClick = {
                            dismiss()
                            viewModel.send(TransactionEditorAction.ActorChanged(null))
                        }
                    )
                    for (member in state.users) {
                        DropdownMenuItem(
                            text = { Text(member.displayName) },
                            leadingIcon = { AvatarBadge(member.initials) },
                            onClick = {
                                dismiss()
                                viewModel.send(TransactionEditorAction.ActorChanged(member.id))
                            }
                        )
                    }
                    HorizontalDivider()
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.operation_add_family_member)) },
                        leadingIcon = { Icon(Icons.Filled.PersonAdd, contentDescription = null) },
                        onClick = {
                            dismiss()
                            viewModel.send(TransactionEditorAction.AddUserTapped)
                        }
                    )
                }

                if (state.isAddingUser) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        OutlinedTextField(
                            value = state.newUserName,
                            onValueChange = { viewModel.send(TransactionEditorAction.NewUserNameChanged(it)) },
                            label = { Text(stringResource(R.string.common_name)) },
                            singleLine = true,
                            modifier = Modifier
                                .weight(1f)
                                .testTag("editor.newUserName")
                        )
                        TextButton(
                            onClick = { viewModel.send(TransactionEditorAction.ConfirmAddUser) },
                            enabled = state.canAddUser,
                            modifier = Modifier.testTag("editor.confirmUser")
                        ) {
                            Text(stringResource(R.string.common_add))
                        }
                        TextButton(onClick = { viewModel.send(TransactionEditorAction.CancelAddUser) }) {
                            Text(stringResource(R.string.common_cancel))
                        }
                    }
                }
            }
        }
    }

    if (showDatePicker) {
        val pickerState = rememberDatePickerState(
            initialSelectedDateMillis = state.localDate.toEpochDay() * 86_400_000L
        )
        DatePickerDialog(
            onDismissRequest = { showDatePicker = false },
            confirmButton = {
                TextButton(onClick = {
                    val millis = pickerState.selectedDateMillis
                    if (millis != null) {
                        val localDay = LocalDate.ofEpochDay(Math.floorDiv(millis, 86_400_000L))
                        viewModel.send(
                            TransactionEditorAction.DateChanged(
                                localDay.atStartOfDay(ZoneId.systemDefault()).toInstant()
                            )
                        )
                    }
                    showDatePicker = false
                }) { Text(stringResource(R.string.common_ok)) }
            },
            dismissButton = {
                TextButton(onClick = { showDatePicker = false }) { Text(stringResource(R.string.common_cancel)) }
            }
        ) {
            DatePicker(state = pickerState)
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.operation_delete_confirm_title)) },
            text = { Text(stringResource(R.string.operation_delete_confirm_message)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    viewModel.send(TransactionEditorAction.Delete)
                }) { Text(stringResource(R.string.common_delete), color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text(stringResource(R.string.common_cancel)) }
            }
        )
    }
}

@Composable
private fun KindPicker(kind: TransactionKind, onKind: (TransactionKind) -> Unit) {
    val kinds = listOf(TransactionKind.EXPENSE, TransactionKind.INCOME, TransactionKind.TRANSFER)
    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
        kinds.forEachIndexed { index, item ->
            SegmentedButton(
                selected = item == kind,
                onClick = { onKind(item) },
                shape = SegmentedButtonDefaults.itemShape(index, kinds.size),
                icon = { Icon(item.icon, contentDescription = null) },
                modifier = Modifier.testTag("editor.kind.${item.name}")
            ) {
                Text(stringResource(item.titleRes))
            }
        }
    }
}

@Composable
private fun DateField(date: String, onClick: () -> Unit) {
    Column {
        Text(stringResource(R.string.operation_date), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickableRow(onClick)
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(date, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        }
        HorizontalDivider()
    }
}

/** a labelled row opening a dropdown; the menu content closes it through [dismiss] */
@Composable
private fun AccountField(
    label: String,
    value: String,
    testTag: String,
    content: @Composable (dismiss: () -> Unit) -> Unit
) {
    var expanded by remember { mutableStateOf(false) }
    Column(modifier = Modifier.testTag(testTag)) {
        Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickableRow { expanded = true }
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(value, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
            Icon(Icons.Filled.ArrowDropDown, contentDescription = null)
        }
        HorizontalDivider()
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            content { expanded = false }
        }
    }
}

private fun Modifier.clickableRow(onClick: () -> Unit): Modifier =
    this.then(Modifier.clickable(onClick = onClick))

@Suppress("unused")
private val zoneMarker = ZoneOffset.UTC

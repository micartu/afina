package com.bearmoni.afina.ui.account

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
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bearmoni.afina.R
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.titleRes
import com.bearmoni.afina.ui.common.icon

/** Port of `AccountEditorView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AccountEditorScreen(
    viewModel: AccountEditorViewModel,
    onEffect: (AccountEditorEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { handler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(AccountEditorAction.Appeared)
    }

    var confirmDelete by remember { mutableStateOf(false) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(if (state.isNew) R.string.account_title_new else R.string.account_title_edit)) },
                navigationIcon = {
                    TextButton(onClick = { handler(AccountEditorEffect.Dismiss) }) { Text(stringResource(R.string.common_cancel)) }
                },
                actions = {
                    if (!state.isNew) {
                        IconButton(
                            onClick = { confirmDelete = true },
                            modifier = Modifier.testTag("accountEditor.delete")
                        ) {
                            Icon(Icons.Filled.Delete, contentDescription = stringResource(R.string.account_delete))
                        }
                    }
                    Button(
                        onClick = { viewModel.send(AccountEditorAction.Save) },
                        enabled = state.canSave,
                        modifier = Modifier
                            .padding(end = 8.dp)
                            .testTag("accountEditor.save")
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
            OutlinedTextField(
                value = state.name,
                onValueChange = { viewModel.send(AccountEditorAction.NameChanged(it)) },
                label = { Text(stringResource(R.string.common_name)) },
                singleLine = true,
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("accountEditor.name")
            )

            Column {
                Text(
                    stringResource(R.string.account_kind),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                Spacer(Modifier.height(6.dp))
                // the kinds wrap into rows; simple flow layout without experimental APIs
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    AccountKind.entries.chunked(3).forEach { row ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            for (kind in row) {
                                FilterChip(
                                    selected = kind == state.kind,
                                    onClick = { viewModel.send(AccountEditorAction.KindChanged(kind)) },
                                    label = { Text(stringResource(kind.titleRes)) },
                                    leadingIcon = {
                                        Icon(kind.icon, contentDescription = null, modifier = Modifier.size(16.dp))
                                    },
                                    modifier = Modifier.testTag("accountEditor.kind.${kind.name}")
                                )
                            }
                        }
                    }
                }
            }

            CurrencyField(
                currency = state.currency,
                onCurrency = { viewModel.send(AccountEditorAction.CurrencyChanged(it)) }
            )

            OutlinedTextField(
                value = state.initialBalanceText,
                onValueChange = { viewModel.send(AccountEditorAction.BalanceChanged(it)) },
                label = { Text(stringResource(R.string.account_opening_balance)) },
                suffix = { Text(state.currency) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(
                    keyboardType = KeyboardType.Decimal,
                    imeAction = ImeAction.Done
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("accountEditor.balance")
            )

            Text(
                stringResource(R.string.account_create_hint),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.account_delete_confirm_title)) },
            text = { Text(stringResource(R.string.account_delete_confirm_message)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    viewModel.send(AccountEditorAction.Delete)
                }) { Text(stringResource(R.string.common_delete), color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text(stringResource(R.string.common_cancel)) }
            }
        )
    }
}

@Composable
private fun CurrencyField(currency: String, onCurrency: (String) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Column {
        Text(
            stringResource(R.string.account_currency),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable { expanded = true }
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(currency, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
            Icon(Icons.Filled.ArrowDropDown, contentDescription = null)
        }
        HorizontalDivider()
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            for (code in CurrencyCodes) {
                DropdownMenuItem(
                    text = { Text(code) },
                    onClick = {
                        expanded = false
                        onCurrency(code)
                    }
                )
            }
        }
    }
}

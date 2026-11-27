package com.bearmoni.afina.ui.settings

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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Logout
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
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
import com.bearmoni.afina.ui.common.SettingsSection
import com.bearmoni.afina.ui.common.ValueRow

/** Port of `SettingsView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    viewModel: SettingsViewModel,
    language: LanguagePreferences,
    onEffect: (SettingsEffect) -> Unit
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val handler by rememberUpdatedState(onEffect)
    val activity = LocalContext.current.findActivity()

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { handler(it) }
    }
    LaunchedEffect(Unit) {
        viewModel.send(SettingsAction.Appeared)
    }

    Scaffold(
        topBar = { TopAppBar(title = { Text(stringResource(R.string.tab_settings)) }) }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // Port of the account section of `SettingsView`: the signed in user
            // and the sign-out used to sit on the Statistics tab.
            SettingsSection(stringResource(R.string.settings_account)) {
                state.user?.let { user ->
                    Box(Modifier.testTag("settings.signedInAs")) {
                        ValueRow(stringResource(R.string.settings_signed_in_as), user)
                    }
                    Spacer(Modifier.height(4.dp))
                    HorizontalDivider()
                    Spacer(Modifier.height(4.dp))
                }

                OutlinedButton(
                    onClick = { viewModel.send(SettingsAction.LogoutTapped) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("settings.logout")
                ) {
                    Icon(
                        Icons.AutoMirrored.Filled.Logout,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.error
                    )
                    Spacer(Modifier.size(8.dp))
                    Text(stringResource(R.string.settings_sign_out), color = MaterialTheme.colorScheme.error)
                }
            }

            SettingsSection(stringResource(R.string.settings_sync)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("settings.syncToggle"),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            stringResource(R.string.settings_sync_with_cloud),
                            style = MaterialTheme.typography.bodyMedium
                        )
                        Text(
                            stringResource(R.string.settings_sync_hint),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    Switch(
                        checked = state.syncEnabled,
                        onCheckedChange = { viewModel.send(SettingsAction.SyncToggled(it)) }
                    )
                }

                Spacer(Modifier.height(4.dp))
                ValueRow(
                    stringResource(R.string.settings_last_sync),
                    state.lastSyncAt?.let { ApiDates.friendlyDate(it) }
                        ?: stringResource(R.string.common_never)
                )

                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = { viewModel.send(SettingsAction.SyncNowTapped) },
                    enabled = state.canSync,
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("settings.syncNow")
                ) {
                    if (state.isSyncing) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp),
                            strokeWidth = 2.dp,
                            color = MaterialTheme.colorScheme.onPrimary
                        )
                    }
                    Text(
                        stringResource(
                            if (state.isSyncing) R.string.settings_syncing else R.string.settings_sync_now
                        )
                    )
                }

                state.syncMessage?.let { message ->
                    Text(
                        message,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.testTag("settings.syncMessage")
                    )
                }

                if (!state.syncEnabled) {
                    Text(
                        stringResource(R.string.settings_sync_disabled_hint),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }

            SettingsSection(stringResource(R.string.settings_language)) {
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
        }
    }
}

/** the `Activity` behind a (possibly wrapped) context */
internal fun Context.findActivity(): Activity? {
    var context = this
    while (context is ContextWrapper) {
        if (context is Activity) return context
        context = context.baseContext
    }
    return null
}

/**
 * The interface language picker of the Settings tab, the counterpart of
 * `LanguagePicker` in `SettingsView.swift`.
 *
 * Switching recreates the activity, which is why the screen shows the language
 * that is *stored*, not the one currently rendered.
 */
@Composable
private fun LanguagePicker(selected: String?, onSelect: (String?) -> Unit) {
    val options = listOf(
        null to stringResource(R.string.settings_language_system),
        "en" to stringResource(R.string.settings_language_en),
        "ru" to stringResource(R.string.settings_language_ru)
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
package com.bearmoni.afina.ui.settings

import com.bearmoni.afina.R
import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.remote.AuthError
import com.bearmoni.afina.data.repository.SyncError
import com.bearmoni.afina.data.repository.SyncService
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.time.Instant

/**
 * Port of `SettingsViewStore`.
 *
 * The signed in user, the sign-out button, the "sync with the cloud" switch and
 * the last sync time all used to live in [com.bearmoni.afina.ui.statistics.StatisticsStore];
 * they moved here so the statistics tab only reports the cache contents.
 */
class SettingsStore(
    private val sync: SyncService,
    private val preferences: SyncPreferences,
    private val auth: AuthService,
    private val strings: Strings,
    scope: CoroutineScope
) : MviStore<SettingsState, SettingsAction, SettingsEffect>(
    SettingsState(
        // the store is created with the screen, so the session is already restored
        lastSyncAt = preferences.lastSyncDate,
        syncEnabled = preferences.syncEnabled,
        user = auth.currentUser?.displayName
    ),
    scope
) {

    override suspend fun reduce(action: SettingsAction) {
        when (action) {
            SettingsAction.Appeared -> reload()

            is SettingsAction.SyncToggled -> {
                preferences.syncEnabled = action.enabled
                setState { it.copy(syncEnabled = action.enabled, syncMessage = null) }
                if (action.enabled) {
                    // turning the switch on is already an explicit request to sync
                    syncNow()
                }
            }

            SettingsAction.SyncNowTapped -> syncNow()

            // Port of `SettingsViewStore.confirmLogout`: a destructive action
            // gets a confirmation first.
            SettingsAction.LogoutTapped -> emit(
                SettingsEffect.ShowAlert(
                    title = strings.get(R.string.settings_sign_out_confirm_title),
                    message = strings.get(R.string.settings_sign_out_confirm_message),
                    kind = SettingsEffect.AlertKind.SIGN_OUT
                )
            )

            // the cache stays on the device; only the session goes away
            SettingsAction.LogoutConfirmed -> emit(SettingsEffect.Logout)
        }
    }

    private fun reload() {
        setState {
            it.copy(
                lastSyncAt = preferences.lastSyncDate,
                syncEnabled = preferences.syncEnabled,
                user = auth.currentUser?.displayName,
                isSyncing = false,
                syncMessage = null
            )
        }
    }

    private fun syncNow() {
        if (!currentState.canSync) return
        setState { it.copy(isSyncing = true, syncMessage = null) }

        launch {
            try {
                val result = sync.sync()
                val finishedAt = Instant.now()
                preferences.lastSyncDate = finishedAt
                setState {
                    it.copy(
                        isSyncing = false,
                        lastSyncAt = finishedAt,
                        syncMessage = result.summary
                    )
                }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
                setState { it.copy(isSyncing = false, syncMessage = null) }
                // the session is gone: `AuthService` already asked for the
                // password, an error alert on the login screen is noise
                if (error !is AuthError.Unauthorized) {
                    emit(
                        SettingsEffect.ShowAlert(
                            title = strings.get(R.string.settings_sync_failed),
                            message = syncErrorMessage(error)
                        )
                    )
                }
            }
        }
    }

    private fun syncErrorMessage(error: Throwable): String = when (error) {
        is SyncError.Offline -> strings.get(R.string.settings_sync_error_offline)
        is SyncError.AlreadyRunning -> strings.get(R.string.settings_sync_error_running)
        else -> error.message ?: strings.get(R.string.settings_sync_error_failed)
    }
}
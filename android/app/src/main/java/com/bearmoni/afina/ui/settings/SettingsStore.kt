package com.bearmoni.afina.ui.settings

import com.bearmoni.afina.R
import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.model.ParsedStatement
import com.bearmoni.afina.data.model.StatementImportError
import com.bearmoni.afina.data.remote.AuthError
import com.bearmoni.afina.data.repository.DataPurgeScope
import com.bearmoni.afina.data.repository.DataPurgeService
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncError
import com.bearmoni.afina.data.repository.SyncService
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.io.File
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
    private val cache: FinanceCache,
    /** deletes the records of the signed in user, locally or everywhere */
    private val purge: DataPurgeService,
    private val strings: Strings,
    /** copies a picked document into a file the parser can read */
    private val openFile: suspend (uri: String) -> File,
    /** reads the operations of a statement; the provider of the section by default */
    private val parseStatement: (ImportProvider, File) -> ParsedStatement = { provider, file ->
        provider.parse(file)
    },
    scope: CoroutineScope,
    /**
     * Where the actions are reduced.
     *
     * The screen wants the main thread; a unit test injects its own dispatcher so
     * a suspending action can be awaited with `runTest`.
     */
    reduceDispatcher: kotlinx.coroutines.CoroutineDispatcher = kotlinx.coroutines.Dispatchers.Main.immediate,
) : MviStore<SettingsState, SettingsAction, SettingsEffect>(
        SettingsState(
            // the store is created with the screen, so the session is already restored
            lastSyncAt = preferences.lastSyncDate,
            syncEnabled = preferences.syncEnabled,
            user = auth.currentUser?.displayName,
        ),
        scope,
        reduceDispatcher,
    ) {
    override suspend fun reduce(action: SettingsAction) {
        when (action) {
            SettingsAction.Appeared -> {
                reload()
            }

            is SettingsAction.SyncToggled -> {
                preferences.syncEnabled = action.enabled
                setState { it.copy(syncEnabled = action.enabled, syncMessage = null) }
                if (action.enabled) {
                    // turning the switch on is already an explicit request to sync
                    syncNow()
                }
            }

            SettingsAction.SyncNowTapped -> {
                syncNow()
            }

            // Port of `SettingsViewStore.confirmLogout`: a destructive action
            // gets a confirmation first.
            SettingsAction.LogoutTapped -> {
                emit(
                    SettingsEffect.ShowAlert(
                        title = strings.get(R.string.settings_sign_out_confirm_title),
                        message = strings.get(R.string.settings_sign_out_confirm_message),
                        kind = SettingsEffect.AlertKind.SIGN_OUT,
                    ),
                )
            }

            // the cache stays on the device; only the session goes away
            SettingsAction.LogoutConfirmed -> {
                emit(SettingsEffect.Logout)
            }

            is SettingsAction.ImportProviderChanged -> {
                setState { it.copy(importProvider = action.provider) }
            }

            SettingsAction.ImportTapped -> {
                if (!currentState.canImport) return
                setState { it.copy(isPickingImportFile = true) }
            }

            SettingsAction.ImportCancelled -> {
                setState { it.copy(isPickingImportFile = false) }
            }

            is SettingsAction.ImportFilePicked -> {
                setState { it.copy(isPickingImportFile = false) }
                readImportFile(action.uri)
            }

            // Port of `SettingsViewStore.confirmDeleteData`: two destructive
            // choices, so the user has to say what has to go.
            SettingsAction.DeleteDataTapped -> {
                confirmDeleteData()
            }

            SettingsAction.DeleteLocalConfirmed -> {
                purgeData(DataPurgeScope.LOCAL_CACHE)
            }

            // a cloud wipe cannot be undone: it gets a second confirmation
            SettingsAction.DeleteEverythingConfirmed -> {
                confirmDeleteEverything()
            }

            SettingsAction.DeleteEverythingFinalConfirmed -> {
                purgeData(DataPurgeScope.EVERYTHING)
            }
        }
    }

    private fun confirmDeleteData() {
        emit(
            SettingsEffect.ShowAlert(
                title = strings.get(R.string.settings_delete_data_confirm_title),
                message = strings.get(R.string.settings_delete_data_confirm_message),
                kind = SettingsEffect.AlertKind.DELETE_DATA,
            ),
        )
    }

    private fun confirmDeleteEverything() {
        emit(
            SettingsEffect.ShowAlert(
                title = strings.get(R.string.settings_delete_everything_confirm_title),
                message = strings.get(R.string.settings_delete_everything_confirm_message),
                kind = SettingsEffect.AlertKind.DELETE_EVERYTHING,
            ),
        )
    }

    /**
     * Port of `SettingsViewStore.purgeData`: the deletion runs in a task, the
     * button reports it, and a failure is told rather than swallowed.
     */
    private fun purgeData(scope: DataPurgeScope) {
        if (!currentState.canDeleteData) return
        setState { it.copy(isDeletingData = true) }

        launch {
            try {
                purge.purge(scope)
                // the cache is empty, so the next sync has to start from nothing
                preferences.lastSyncDate = null
                setState { it.copy(isDeletingData = false, lastSyncAt = null, syncMessage = null) }
                emit(
                    SettingsEffect.ShowAlert(
                        title = strings.get(R.string.settings_delete_finished),
                        message = strings.get(R.string.settings_delete_finished_message),
                    ),
                )
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
                setState { it.copy(isDeletingData = false) }
                // the session is gone: the login screen is already on its way
                if (error is AuthError.Unauthorized) return@launch
                emit(
                    SettingsEffect.ShowAlert(
                        title = strings.get(R.string.settings_delete_failed),
                        message = error.message ?: strings.get(R.string.settings_delete_failed_message),
                    ),
                )
            }
        }
    }

    private fun reload() {
        setState {
            it.copy(
                lastSyncAt = preferences.lastSyncDate,
                syncEnabled = preferences.syncEnabled,
                user = auth.currentUser?.displayName,
                isSyncing = false,
                syncMessage = null,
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
                        syncMessage = result.summary,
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
                            message = syncErrorMessage(error),
                        ),
                    )
                }
            }
        }
    }

    /**
     * A picked statement is read here, before the review screen opens: a file
     * the parser cannot make sense of has to fail next to the settings, not
     * behind a screen the user has already committed to.
     *
     * Port of `SettingsViewStore.readImportFile`.
     */
    private suspend fun readImportFile(uri: String) {
        if (currentState.isReadingImportFile) return
        setState { it.copy(isReadingImportFile = true) }

        val provider = currentState.importProvider
        try {
            val statement = parseStatement(provider, openFile(uri))
            val account =
                cache.loadAccounts().firstOrNull()
                    ?: throw StatementImportError.EmptyAccount()
            setState { it.copy(isReadingImportFile = false) }
            emit(SettingsEffect.OpenImportReview(provider, statement, account))
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Throwable) {
            setState { it.copy(isReadingImportFile = false) }
            emit(
                SettingsEffect.ShowAlert(
                    title = strings.get(R.string.import_failed_title),
                    message = importErrorMessage(error),
                ),
            )
        }
    }

    private fun importErrorMessage(error: Throwable): String =
        when (error) {
            is StatementImportError.EmptyAccount -> strings.get(R.string.import_error_no_account)
            is StatementImportError.NoOperationsFound -> strings.get(R.string.import_error_no_operations)
            is StatementImportError.UnreadableFile -> strings.get(R.string.import_error_unreadable)
            else -> strings.get(R.string.import_error_unreadable)
        }

    private fun syncErrorMessage(error: Throwable): String =
        when (error) {
            is SyncError.Offline -> strings.get(R.string.settings_sync_error_offline)
            is SyncError.AlreadyRunning -> strings.get(R.string.settings_sync_error_running)
            else -> error.message ?: strings.get(R.string.settings_sync_error_failed)
        }
}
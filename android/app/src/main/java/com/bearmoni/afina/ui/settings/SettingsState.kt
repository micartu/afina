package com.bearmoni.afina.ui.settings

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.ParsedStatement
import java.time.Instant

/** Port of `SettingsViewState` plus the sync fields the tab renders. */
data class SettingsState(
    val isSyncing: Boolean = false,
    val lastSyncAt: Instant? = null,
    val syncEnabled: Boolean = false,
    val syncMessage: String? = null,
    /** display name of the signed in user, `null` before the first lookup */
    val user: String? = null,
    /** the bank whose statements the picker offers */
    val importProvider: ImportProvider = ImportProvider.default,
    /** the system file picker is open */
    val isPickingImportFile: Boolean = false,
    /** a picked file is being parsed */
    val isReadingImportFile: Boolean = false,
    /** the records are being deleted, the button shows a spinner */
    val isDeletingData: Boolean = false,
) : MviState {
    val canSync: Boolean get() = !isSyncing && syncEnabled

    /** a second pick would race the first one */
    val canImport: Boolean get() = !isPickingImportFile && !isReadingImportFile

    /** a running deletion must not be started a second time */
    val canDeleteData: Boolean get() = !isDeletingData
}

/** Port of `SettingsViewAction`. */
sealed interface SettingsAction : MviAction {
    data object Appeared : SettingsAction

    data class SyncToggled(
        val enabled: Boolean,
    ) : SettingsAction

    data object SyncNowTapped : SettingsAction

    /** "Sign out" was tapped: ask for confirmation first. */
    data object LogoutTapped : SettingsAction

    /** The user confirmed the sign-out alert. */
    data object LogoutConfirmed : SettingsAction

    /** another bank was picked in the import section */
    data class ImportProviderChanged(
        val provider: ImportProvider,
    ) : SettingsAction

    /** "Import statement" was tapped: open the file picker */
    data object ImportTapped : SettingsAction

    /** the picker was dismissed without a file */
    data object ImportCancelled : SettingsAction

    /** the picker returned a file to read */
    data class ImportFilePicked(
        val uri: String,
    ) : SettingsAction

    /** "Delete data" was tapped: ask what has to go first. */
    data object DeleteDataTapped : SettingsAction

    /** the user only wants the device to forget the records */
    data object DeleteLocalConfirmed : SettingsAction

    /** the user picked the cloud wipe: a second confirmation is required */
    data object DeleteEverythingConfirmed : SettingsAction

    /** the second, explicit confirmation of the irreversible deletion */
    data object DeleteEverythingFinalConfirmed : SettingsAction
}

/** Port of `SettingsCoordinatorEvent` and the coordinator's alerts. */
sealed interface SettingsEffect : MviEffect {
    /** which button set an alert gets: the confirmations or a plain "OK" */
    enum class AlertKind { SIGN_OUT, DELETE_DATA, DELETE_EVERYTHING, PLAIN }

    data class ShowAlert(
        val title: String,
        val message: String,
        val kind: AlertKind = AlertKind.PLAIN,
    ) : SettingsEffect

    /** Port of `SettingsCoordinatorEvent.logout`: the root drops the session. */
    data object Logout : SettingsEffect

    /** the statement was read: the review screen opens for it */
    data class OpenImportReview(
        val provider: ImportProvider,
        val statement: ParsedStatement,
        val account: FinanceAccount,
    ) : SettingsEffect
}
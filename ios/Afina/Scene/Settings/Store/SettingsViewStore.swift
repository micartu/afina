//
//  SettingsViewStore.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import CommonFun
import SwiftUI

/// The preferences tab: the signed in user with the sign-out button, the
/// "sync with the cloud" switch, the manual sync and the interface language.
///
/// All of those used to live in ``StatisticsViewStore``; they moved here so the
/// statistics tab only reports what is in the cache.
final class SettingsViewStore: Store, ObservableObject {
    @MainActor @Published var state: SettingsViewState = .initial

    @MainActor @Published var syncEnabled: Bool

    private let coordinator: SettingsCoordinator
    private let sync: SyncService
    private let preferences: SyncPreferences
    private let auth: AuthService
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let purge: DataPurgeService

    @MainActor
    init(
        coordinator: SettingsCoordinator,
        sync: SyncService,
        preferences: SyncPreferences,
        auth: AuthService,
        cache: FinanceCache,
        api: FinanceApiService,
        purge: DataPurgeService
    ) {
        self.coordinator = coordinator
        self.sync = sync
        self.preferences = preferences
        self.auth = auth
        self.cache = cache
        self.api = api
        self.purge = purge
        self.syncEnabled = preferences.syncEnabled
        self.state.lastSync = preferences.lastSyncDate
        self.state.user = auth.currentUser?.displayName
    }
}

// MARK: - Actions

extension SettingsViewStore {
    @MainActor func send(_ action: SettingsViewAction) {
        switch action {
        case .appeared:
            reload()

        case let .syncToggled(enabled):
            syncEnabled = enabled
            preferences.syncEnabled = enabled
            if enabled {
                // turning the switch on is already an explicit request to sync
                performSync()
            }

        case .syncNowTapped:
            performSync()

        case .logoutTapped:
            confirmLogout()

        case let .importProviderChanged(provider):
            state.importProvider = provider

        case .importTapped:
            state.isPickingImportFile = true

        case .importCancelled:
            state.isPickingImportFile = false

        case let .importFilePicked(url):
            state.isPickingImportFile = false
            readImportFile(url)

        case .deleteDataTapped:
            confirmDeleteData()

        case .deleteLocalConfirmed:
            purgeData(.localCache)

        case .deleteEverythingConfirmed:
            // wiping the cloud copy cannot be undone: ask once more
            confirmDeleteEverything()

        case .deleteEverythingFinalConfirmed:
            purgeData(.everything)
        }
    }
}

// MARK: - Private

private extension SettingsViewStore {
    /// A rejected refresh token cannot be fixed by another sync attempt.
    @MainActor func presentSignInRequired(_ error: AuthError) {
        coordinator.presentAlert(
            CustomAlert(
                title: L10n.t("settings.signInAgain"),
                message: error.localizedDescription,
                buttons: [
                    .actionButton(title: L10n.t("common.ok")) { [weak self] in
                        self?.auth.notifySessionExpired()
                    }
                ]
            )
        )
    }

    @MainActor func reload() {
        state.lastSync = preferences.lastSyncDate
        state.user = auth.currentUser?.displayName
        state.isSyncing = false
    }

    /// A picked statement is read here, before the review screen opens: a file
    /// the parser cannot make sense of has to fail next to the settings, not
    /// behind a sheet.
    @MainActor func readImportFile(_ url: URL) {
        guard !state.isReadingImportFile else { return }
        state.isReadingImportFile = true

        let provider = state.importProvider
        Task { [cache, weak self] in
            defer { url.stopAccessingSecurityScopedResource() }
            let accessed = url.startAccessingSecurityScopedResource()
            if !accessed {
                // the picker of a sandboxed app hands the file out with a
                // scoped permission; without it the read below fails with a
                // permission error which is better than silently doing nothing
                _ = url.startAccessingSecurityScopedResource()
            }

            let accounts = await cache.loadAccounts()
            guard let self else { return }

            do {
                let statement = try provider.parse(url: url)
                guard let account = accounts.first else {
                    throw StatementImportError.emptyAccount
                }
                self.state.importAccount = account
                self.state.isReadingImportFile = false
                self.coordinator.openImportReview(
                    ImportReviewContext(
                        provider: provider,
                        statement: statement,
                        accountId: account.id
                    )
                )
            } catch {
                self.state.isReadingImportFile = false
                self.coordinator.presentAlert(
                    CustomAlert.ok(
                        title: L10n.t("import.failedTitle"),
                        message: error.localizedDescription
                    )
                )
            }
        }
    }

    /// The cache stays on the device, so the confirmation says so.
    @MainActor func confirmLogout() {
        coordinator.presentAlert(
            CustomAlert(
                title: L10n.t("settings.signOutConfirmTitle"),
                message: L10n.t("settings.signOutConfirmMessage"),
                buttons: [
                    .destructiveButton(title: L10n.t("settings.signOut")) { [weak self] in
                        self?.coordinator.logout()
                    },
                    .cancelButton(title: L10n.t("common.cancel"))
                ]
            )
        )
    }

    /// The two choices are named after what they touch, so the confirmation
    /// says which one keeps the records in the cloud.
    @MainActor func confirmDeleteData() {
        coordinator.presentAlert(
            CustomAlert(
                title: L10n.t("settings.deleteDataConfirmTitle"),
                message: L10n.t("settings.deleteDataConfirmMessage"),
                buttons: [
                    .destructiveButton(title: L10n.t("settings.deleteLocalOnly")) { [weak self] in
                        self?.send(.deleteLocalConfirmed)
                    },
                    .destructiveButton(title: L10n.t("settings.deleteEverything")) { [weak self] in
                        self?.send(.deleteEverythingConfirmed)
                    },
                    .cancelButton(title: L10n.t("common.cancel"))
                ]
            )
        )
    }

    @MainActor func confirmDeleteEverything() {
        delay(0.3) { [weak self] in
            self?.coordinator.presentAlert(
                CustomAlert(
                    title: L10n.t("settings.deleteEverythingConfirmTitle"),
                    message: L10n.t("settings.deleteEverythingConfirmMessage"),
                    buttons: [
                        .destructiveButton(title: L10n.t("settings.deleteEverything")) { [weak self] in
                            self?.send(.deleteEverythingFinalConfirmed)
                        },
                        .cancelButton(title: L10n.t("common.cancel"))
                    ]
                )
            )
        }
    }

    /// The cache is emptied here, the deletion of the cloud copy happens in
    /// ``DataPurgeService``; "last sync" is meaningless for an empty cache.
    @MainActor func purgeData(_ scope: DataPurgeScope) {
        guard !state.isDeletingData else { return }
        state.isDeletingData = true

        Task { [purge, weak self] in
            do {
                try await purge.purge(scope)
                guard let self else { return }
                self.state.isDeletingData = false
                self.preferences.lastSyncDate = nil
                self.state.lastSync = nil
                // every other tab shows records which are gone now
                self.coordinator.didSync()
                self.coordinator.presentAlert(
                    CustomAlert.ok(title: L10n.t("settings.deleteFinished"))
                )
            } catch AuthError.unauthorized {
                guard let self else { return }
                self.state.isDeletingData = false
            } catch let error as AuthError {
                guard let self else { return }
                self.state.isDeletingData = false
                self.presentSignInRequired(error)
            } catch {
                guard let self else { return }
                self.state.isDeletingData = false
                self.coordinator.presentAlert(
                    CustomAlert.ok(
                        title: L10n.t("settings.deleteFailed"),
                        message: error.localizedDescription
                    )
                )
            }
        }
    }

    @MainActor func performSync() {
        guard !state.isSyncing else { return }
        state.isSyncing = true

        Task { [sync, weak self] in
            do {
                let result = try await sync.sync()
                guard let self else { return }
                self.state.isSyncing = false
                self.preferences.lastSyncDate = Date()
                self.state.lastSync = self.preferences.lastSyncDate
                // the other tabs hold records the sync may have replaced
                self.coordinator.didSync()
                self.coordinator.presentAlert(
                    CustomAlert.ok(title: L10n.t("settings.syncFinished"), message: result.summary)
                )
            } catch AuthError.unauthorized {
                // the session is gone: AuthService already asked for the password,
                // an error alert on top of the login screen would only be noise
                guard let self else { return }
                self.state.isSyncing = false
            } catch let error as AuthError {
                guard let self else { return }
                self.state.isSyncing = false
                self.presentSignInRequired(error)
            } catch {
                guard let self else { return }
                self.state.isSyncing = false
                self.coordinator.presentAlert(
                    CustomAlert.ok(title: L10n.t("settings.syncFailed"), message: error.localizedDescription)
                )
            }
        }
    }
}

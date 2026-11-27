//
//  SettingsViewStore.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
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

    @MainActor
    init(
        coordinator: SettingsCoordinator,
        sync: SyncService,
        preferences: SyncPreferences,
        auth: AuthService
    ) {
        self.coordinator = coordinator
        self.sync = sync
        self.preferences = preferences
        self.auth = auth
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
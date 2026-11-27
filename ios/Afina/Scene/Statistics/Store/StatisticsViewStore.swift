//
//  StatisticsViewStore.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import SwiftUI

final class StatisticsViewStore: Store, ObservableObject {
    @MainActor @Published var state: StatisticsViewState = .initial

    @MainActor @Published var syncEnabled: Bool

    private let coordinator: StatisticsCoordinator
    private let cache: FinanceCache
    private let sync: SyncService
    private let preferences: SyncPreferences
    private let auth: AuthService

    @MainActor
    init(
        coordinator: StatisticsCoordinator,
        cache: FinanceCache,
        sync: SyncService,
        preferences: SyncPreferences,
        auth: AuthService
    ) {
        self.coordinator = coordinator
        self.cache = cache
        self.sync = sync
        self.preferences = preferences
        self.auth = auth
        self.syncEnabled = preferences.syncEnabled
        self.state.lastSync = preferences.lastSyncDate
        self.state.user = auth.currentUser?.displayName
    }
}

// MARK: - Actions

extension StatisticsViewStore {
    @MainActor func send(_ action: StatisticsViewAction) {
        switch action {
        case .appeared, .reload:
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
            coordinator.presentAlert(
                CustomAlert(
                    title: L10n.t("statistics.signOutConfirmTitle"),
                    message: L10n.t("statistics.signOutConfirmMessage"),
                    buttons: [
                        .destructiveButton(title: L10n.t("statistics.signOut")) { [weak self] in
                            self?.coordinator.logout()
                        },
                        .cancelButton(title: L10n.t("common.cancel"))
                    ]
                )
            )
        }
    }
}

// MARK: - Private

private extension StatisticsViewStore {
    /// A rejected refresh token cannot be fixed by another sync attempt.
    @MainActor func presentSignInRequired(_ error: AuthError) {
        coordinator.presentAlert(
            CustomAlert(
                title: L10n.t("statistics.signInAgain"),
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
        Task { [cache, weak self, preferences] in
            let stats = await cache.statistics()
            guard let self else { return }
            self.state.stats = stats
            self.state.accounts = stats.accounts
            self.state.pending = stats.pending
            self.state.lastSync = preferences.lastSyncDate
            self.state.isLoading = false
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
                self.reload()
                self.coordinator.didSync()
                self.coordinator.presentAlert(
                    CustomAlert.ok(title: L10n.t("statistics.syncFinished"), message: result.summary)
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
                    CustomAlert.ok(title: L10n.t("statistics.syncFailed"), message: error.localizedDescription)
                )
            }
        }
    }
}

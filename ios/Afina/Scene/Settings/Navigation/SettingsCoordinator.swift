//
//  SettingsCoordinator.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import SwiftUI

final class SettingsCoordinator: Coordinator {
    private let eventSubject = PassthroughSubject<SettingsCoordinatorEvent, Never>()

    let navigationController = NavigationController()
    let dataChangedSubject = PassthroughSubject<Void, Never>()

    /// fired after a sync replaced cached records, so the other tabs reload
    var dataChanged: AnyPublisher<Void, Never> {
        dataChangedSubject.eraseToAnyPublisher()
    }

    private let preferences: SyncPreferences
    let language: LanguagePreferences
    private let auth: AuthService
    private let sync: SyncService

    private lazy var store = SettingsViewStore(
        coordinator: self,
        sync: sync,
        preferences: preferences,
        auth: auth
    )

    @ViewBuilder @MainActor var rootView: some View {
        SettingsView(store: store, language: language)
            .navigationDestination(for: SettingsCoordinatorRoute.self, destination: coordinate(_:))
    }

    init(
        sync: SyncService,
        preferences: SyncPreferences,
        language: LanguagePreferences,
        auth: AuthService
    ) {
        self.sync = sync
        self.preferences = preferences
        self.language = language
        self.auth = auth
    }
}

// MARK: - Event Emitter

extension SettingsCoordinator: EventEmitting {
    var eventPublisher: AnyPublisher<SettingsCoordinatorEvent, Never> {
        eventSubject.eraseToAnyPublisher()
    }
}

// MARK: - Coordinating

extension SettingsCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: SettingsCoordinatorRoute) -> some View {
        switch route {
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Methods

extension SettingsCoordinator {
    func reload() {
        store.send(.appeared)
    }

    func didSync() {
        dataChangedSubject.send(())
    }

    func logout() {
        eventSubject.send(.logout)
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}
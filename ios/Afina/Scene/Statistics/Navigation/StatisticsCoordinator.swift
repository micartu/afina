//
//  StatisticsCoordinator.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import SwiftUI

final class StatisticsCoordinator: Coordinator {
    private let eventSubject = PassthroughSubject<StatisticsCoordinatorEvent, Never>()

    let navigationController = NavigationController()
    let dataChangedSubject = PassthroughSubject<Void, Never>()

    var dataChanged: AnyPublisher<Void, Never> {
        dataChangedSubject.eraseToAnyPublisher()
    }

    private let cache: FinanceCache
    private let preferences: SyncPreferences
    let language: LanguagePreferences
    private let auth: AuthService

    private lazy var store = StatisticsViewStore(
        coordinator: self,
        cache: cache,
        sync: sync,
        preferences: preferences,
        auth: auth
    )

    private let sync: SyncService

    @ViewBuilder @MainActor var rootView: some View {
        StatisticsView(store: store, language: language)
            .navigationDestination(for: StatisticsCoordinatorRoute.self, destination: coordinate(_:))
    }

    init(
        cache: FinanceCache,
        sync: SyncService,
        preferences: SyncPreferences,
        language: LanguagePreferences,
        auth: AuthService
    ) {
        self.cache = cache
        self.sync = sync
        self.preferences = preferences
        self.language = language
        self.auth = auth
    }
}

// MARK: - Event Emitter

extension StatisticsCoordinator: EventEmitting {
    var eventPublisher: AnyPublisher<StatisticsCoordinatorEvent, Never> {
        eventSubject.eraseToAnyPublisher()
    }
}

// MARK: - Coordinating

extension StatisticsCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: StatisticsCoordinatorRoute) -> some View {
        switch route {
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Methods

extension StatisticsCoordinator {
    func reload() {
        store.send(.reload)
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

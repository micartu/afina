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
    private let cache: FinanceCache
    private let api: FinanceApiService
    /// kept alive while the review of an imported statement is on screen
    private var importCoordinator: ImportCoordinator?

    private lazy var store = SettingsViewStore(
        coordinator: self,
        sync: sync,
        preferences: preferences,
        auth: auth,
        cache: cache,
        api: api,
        purge: DataPurgeService(cache: cache, remote: FinanceRemoteBridge(api: api))
    )

    @ViewBuilder @MainActor var rootView: some View {
        SettingsView(store: store, language: language)
            .navigationDestination(for: SettingsCoordinatorRoute.self, destination: coordinate(_:))
            .sheetDestination(for: SettingsCoordinatorRoute.self, sheet: coordinate(_:))
    }

    init(
        sync: SyncService,
        preferences: SyncPreferences,
        language: LanguagePreferences,
        auth: AuthService,
        cache: FinanceCache,
        api: FinanceApiService
    ) {
        self.sync = sync
        self.preferences = preferences
        self.language = language
        self.auth = auth
        self.cache = cache
        self.api = api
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
        case .importReview:
            if let importCoordinator {
                CoordinatedView(importCoordinator)
            }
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

    /// shows the operations of a statement the settings tab just read
    func openImportReview(_ context: ImportReviewContext) {
        let coordinator = ImportCoordinator(
            cache: cache,
            api: api,
            context: context
        ) { [weak self] count in
            guard let self else { return }
            self.navigationController.sheetPath.sheet = nil
            self.importCoordinator = nil
            guard count > 0 else { return }
            // the other tabs show records the import just added
            self.dataChangedSubject.send(())
            self.store.send(.appeared)
        }
        importCoordinator = coordinator
        navigationController.presentSheet(SettingsCoordinatorRoute.importReview(context))
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}
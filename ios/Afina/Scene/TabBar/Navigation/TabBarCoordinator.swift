//
//  TabBarCoordinator.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import SwiftUI

final class TabBarCoordinator: ObservableObject {
    private var cancellables = Set<AnyCancellable>()
    private let eventSubject = PassthroughSubject<TabBarCoordinatorEvent, Never>()

    let startCoordinator: StartCoordinator
    let accountsCoordinator: AccountsCoordinator
    let statisticsCoordinator: StatisticsCoordinator
    let settingsCoordinator: SettingsCoordinator

    let tabs: [TabBarItem] = TabBarItem.allCases

    /// the tab titles are plain strings, so the view re-renders from this object
    let language: LanguagePreferences

    @Published
    var selectedTab: TabBarItem = .start

    /// fired when a flow changed the cached data, so the other tabs refresh
    var dataChanged: AnyPublisher<Void, Never> {
        startCoordinator.dataChanged
            .merge(with: accountsCoordinator.dataChanged)
            .merge(with: settingsCoordinator.dataChanged)
            .eraseToAnyPublisher()
    }

    init(
        cache: FinanceCache,
        api: FinanceApiService,
        sync: SyncService,
        preferences: SyncPreferences,
        language: LanguagePreferences,
        auth: AuthService
    ) {
        startCoordinator = StartCoordinator(cache: cache, api: api)
        accountsCoordinator = AccountsCoordinator(cache: cache, api: api)
        self.language = language
        statisticsCoordinator = StatisticsCoordinator(cache: cache)
        settingsCoordinator = SettingsCoordinator(
            sync: sync,
            preferences: preferences,
            language: language,
            auth: auth,
            cache: cache,
            api: api
        )

        // the sign-out lives in the settings tab
        settingsCoordinator.eventPublisher
            .sink { [weak self] event in
                switch event {
                case .logout:
                    self?.eventSubject.send(.logout)
                }
            }
            .store(in: &cancellables)

        // a sync from the settings tab replaces records, so every list reloads
        accountsCoordinator.dataChanged
            .merge(with: settingsCoordinator.dataChanged)
            .sink { [weak self] in
                self?.startCoordinator.reload()
            }
            .store(in: &cancellables)

        startCoordinator.dataChanged
            .merge(with: settingsCoordinator.dataChanged)
            .sink { [weak self] in
                self?.accountsCoordinator.reload()
            }
            .store(in: &cancellables)

        startCoordinator.dataChanged
            .merge(with: accountsCoordinator.dataChanged)
            .merge(with: settingsCoordinator.dataChanged)
            .sink { [weak self] in
                self?.statisticsCoordinator.reload()
            }
            .store(in: &cancellables)
    }
}

// MARK: - Methods

extension TabBarCoordinator {
    func reloadAll() {
        startCoordinator.reload()
        accountsCoordinator.reload()
        statisticsCoordinator.reload()
        settingsCoordinator.reload()
    }
}

// MARK: - Event emitter

extension TabBarCoordinator: EventEmitting {
    var eventPublisher: AnyPublisher<TabBarCoordinatorEvent, Never> {
        eventSubject.eraseToAnyPublisher()
    }
}
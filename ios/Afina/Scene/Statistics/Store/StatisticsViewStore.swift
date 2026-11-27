//
//  StatisticsViewStore.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import SwiftUI

/// Read-only report of what the local cache holds.
///
/// The sync switch, the interface language, the signed in user and the sign-out
/// button used to live here as well; all of them moved to ``SettingsViewStore``
/// when the settings tab appeared.
final class StatisticsViewStore: Store, ObservableObject {
    @MainActor @Published var state: StatisticsViewState = .initial

    private let coordinator: StatisticsCoordinator
    private let cache: FinanceCache

    @MainActor
    init(
        coordinator: StatisticsCoordinator,
        cache: FinanceCache
    ) {
        self.coordinator = coordinator
        self.cache = cache
    }
}

// MARK: - Actions

extension StatisticsViewStore {
    @MainActor func send(_ action: StatisticsViewAction) {
        switch action {
        case .appeared, .reload:
            reload()
        }
    }
}

// MARK: - Private

private extension StatisticsViewStore {
    @MainActor func reload() {
        Task { [cache, weak self] in
            let stats = await cache.statistics()
            guard let self else { return }
            self.state.stats = stats
            self.state.accounts = stats.accounts
            self.state.pending = stats.pending
            self.state.isLoading = false
        }
    }
}
//
//  StatisticsCoordinator.swift
//  Afina
//

import Caching
import Combine
import AfinaNet
import SwiftUI

/// Reports what the local cache holds.
///
/// It has no flow that leaves the screen: the sync options, the interface
/// language and the sign-out button all live in ``SettingsCoordinator``.
final class StatisticsCoordinator: Coordinator {
    let navigationController = NavigationController()

    private let cache: FinanceCache

    private lazy var store = StatisticsViewStore(
        coordinator: self,
        cache: cache
    )

    @ViewBuilder @MainActor var rootView: some View {
        StatisticsView(store: store)
            .navigationDestination(for: StatisticsCoordinatorRoute.self, destination: coordinate(_:))
    }

    init(cache: FinanceCache) {
        self.cache = cache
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
}
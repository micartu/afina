//
//  StartViewStore.swift
//  Afina
//

import Caching
import Combine
import SwiftUI

final class StartViewStore: Store, ObservableObject {
    @MainActor @Published var state: StartViewState = .initial

    private let coordinator: StartCoordinator
    private let cache: FinanceCache

    @MainActor
    init(coordinator: StartCoordinator, cache: FinanceCache) {
        self.coordinator = coordinator
        self.cache = cache
    }
}

// MARK: - Actions

extension StartViewStore {
    @MainActor func send(_ action: StartViewAction) {
        switch action {
        case .appeared:
            reload()

        case let .queryChanged(query):
            state.query = query

        case let .rangeChanged(range):
            state.range = range

        case let .transactionTapped(transaction):
            coordinator.openEditor(.edit(transaction))

        case .createTransactionTapped:
            let accountId = state.allTransactions.first?.accountId
                ?? state.accountsById.keys.first
                ?? ""
            coordinator.openEditor(.new(accountId: accountId))

        case .reload:
            reload()
        }
    }
}

// MARK: - Private

private extension StartViewStore {
    @MainActor func reload() {
        Task { [cache, weak self] in
            let accounts = await cache.loadAccounts()
            let transactions = await cache.loadTransactions()
            guard let self else { return }
            self.state.accountsById = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
            self.state.allTransactions = transactions
            self.state.isLoading = false
        }
    }
}

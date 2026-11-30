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
            // the range buttons and the custom period of the filter sheet are
            // the same dimension: picking a range drops the custom period
            state.filter.startDate = nil
            state.filter.endDate = nil

        case let .accountFilterChanged(accountId):
            state.filter.accountId = accountId

        case let .userFilterChanged(userId):
            state.filter.userId = userId

        case let .dateFilterChanged(start, end):
            state.filter.startDate = start
            state.filter.endDate = end

        case .resetFilters:
            state.filter = .none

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
            let users = await cache.loadUsers()
            guard let self else { return }
            self.state.accountsById = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
            self.state.allTransactions = transactions
            // the filter sheet offers the members by name, not in the cache order
            self.state.users = users.sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
            self.state.isLoading = false
        }
    }
}

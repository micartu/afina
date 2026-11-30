//
//  ReportsViewStore.swift
//  Afina
//

import Caching
import Combine
import SwiftUI

/// Report of the operations of the chosen period, grouped by category, user
/// and account.
///
/// The records are read from the cache once; switching the period or the
/// grouping only rebuilds the list, so the screen reacts without a round trip.
final class ReportsViewStore: Store, ObservableObject {
    @MainActor @Published var state: ReportsViewState = .initial

    private let cache: FinanceCache

    /// the records the report is built from
    private var transactions: [FinanceTransaction] = []
    private var users: [FinanceUser] = []
    private var accounts: [FinanceAccount] = []
    private var categories: [FinanceCategory] = []

    @MainActor
    init(cache: FinanceCache) {
        self.cache = cache
    }
}

// MARK: - Actions

extension ReportsViewStore {
    @MainActor func send(_ action: ReportsViewAction) {
        switch action {
        case .appeared, .reload:
            reload()
        case let .select(period):
            state.period = period
            rebuild()
        case let .selectUser(id):
            state.userFilter = id
            rebuild()
        case let .toggle(grouping):
            if state.grouping.contains(grouping) {
                state.grouping.remove(grouping)
            } else {
                state.grouping.insert(grouping)
            }
            rebuild()
        }
    }
}

// MARK: - Private

private extension ReportsViewStore {
    @MainActor func reload() {
        Task { [cache, weak self] in
            async let transactions = cache.loadTransactions()
            async let users = cache.loadUsers()
            async let accounts = cache.loadAccounts()
            async let categories = cache.loadCategories()

            let loaded = await (transactions, users, accounts, categories)
            guard let self else { return }

            self.transactions = loaded.0
            self.users = loaded.1
            self.accounts = loaded.2
            self.categories = loaded.3
            // the family members are offered by name, not in the cache order
            self.state.members = loaded.1.sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }

            self.state.isLoading = false
            self.rebuild()
        }
    }

    @MainActor func rebuild() {
        let interval = state.period.interval()
        let shown = ReportsBuilder.shown(
            transactions: transactions,
            interval: interval,
            userFilter: state.userFilter
        )
        let sums = shown.reportSums

        state.rows = ReportsBuilder.rows(
            transactions: transactions,
            users: users,
            accounts: accounts,
            categories: categories,
            grouping: state.grouping,
            interval: interval,
            userFilter: state.userFilter
        )
        state.operations = shown.count
        state.total = sums.total
        state.income = sums.income
        state.expense = sums.expense
        state.currency = currency(for: shown)
    }

    /// the currency of the accounts the shown operations belong to
    @MainActor func currency(for shown: [FinanceTransaction]) -> String {
        let byId = Dictionary(accounts.map { ($0.id, $0.currency) }) { first, _ in first }
        if let code = shown.compactMap({ byId[$0.accountId] }).first {
            return code
        }
        return accounts.first?.currency ?? ""
    }
}
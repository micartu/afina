//
//  AccountsViewStore.swift
//  Afina
//

import Caching
import Combine
import SwiftUI

final class AccountsViewStore: Store, ObservableObject {
    @MainActor @Published var state: AccountsViewState = .initial

    private let coordinator: AccountsCoordinator
    private let cache: FinanceCache

    @MainActor
    init(coordinator: AccountsCoordinator, cache: FinanceCache) {
        self.coordinator = coordinator
        self.cache = cache
    }
}

extension AccountsViewStore {
    @MainActor func send(_ action: AccountsViewAction) {
        switch action {
        case .appeared, .reload:
            reload()
        case let .accountTapped(account):
            coordinator.openAccount(account)
        case .addAccountTapped:
            coordinator.openAccountEditor(nil)
        case let .editAccountTapped(account):
            coordinator.openAccountEditor(account)
        case let .showEmptyAccountsToggled(isOn):
            state.showEmptyAccounts = isOn
        }
    }
}

private extension AccountsViewStore {
    @MainActor func reload() {
        Task { [cache, weak self] in
            let accounts = await cache.loadAccounts()
            let transactions = await cache.loadTransactions()
            guard let self else { return }

            let byAccount = Dictionary(grouping: transactions, by: \.accountId)
            self.state.summaries = accounts.map { account in
                let items = byAccount[account.id] ?? []
                let balance = account.initialBalance + items.reduce(0) { $0 + $1.amount }
                return AccountSummary(
                    account: account,
                    transactionsCount: items.count,
                    balance: balance
                )
            }
            self.state.isLoading = false
        }
    }
}

// MARK: - Per account

final class AccountTransactionsStore: Store, ObservableObject {
    @MainActor @Published var state: AccountTransactionsState = .initial

    private let coordinator: AccountsCoordinator
    private let cache: FinanceCache
    private let accountId: String
    private let accountName: String
    private var cancellables: Set<AnyCancellable> = []

    @MainActor
    init(coordinator: AccountsCoordinator, cache: FinanceCache, accountId: String, accountName: String) {
        self.coordinator = coordinator
        self.cache = cache
        self.accountId = accountId
        self.accountName = accountName

        // the pushed view does not get another onAppear when the editor sheet
        // is dismissed, so reload whenever the underlying data changes (e.g. after
        // a transaction is deleted in the editor)
        coordinator.dataChanged
            .sink { [weak self] _ in
                Task { @MainActor in self?.reload() }
            }
            .store(in: &cancellables)
    }

    @MainActor func send(_ action: AccountTransactionsAction) {
        switch action {
        case .appeared, .reload:
            reload()
        case .createTransactionTapped:
            coordinator.openEditor(.new(accountId: accountId))
        case let .transactionTapped(transaction):
            coordinator.openEditor(.edit(transaction))
        case .editAccountTapped:
            coordinator.openAccountEditor(state.account)
        }
    }

    @MainActor private func reload() {
        Task { [cache, weak self, accountId] in
            let accounts = await cache.loadAccounts()
            let transactions = await cache.loadTransactions(accountId: accountId)
            guard let self else { return }
            self.state.account = accounts.first { $0.id == accountId }
            self.state.transactions = transactions
            self.state.total = transactions.reduce(0) { $0 + $1.amount }
            self.state.isLoading = false
        }
    }
}

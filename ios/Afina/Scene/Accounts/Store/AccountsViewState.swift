//
//  AccountsViewState.swift
//  Afina
//

import Caching
import Foundation

struct AccountSummary: Identifiable, Hashable {
    var id: String { account.id }
    let account: FinanceAccount
    let transactionsCount: Int
    let balance: Double
}

struct AccountsViewState {
    static var initial = AccountsViewState()

    var isLoading = true
    var summaries: [AccountSummary] = []

    var isEmpty: Bool {
        !isLoading && summaries.isEmpty
    }
}

struct AccountTransactionsState {
    static var initial = AccountTransactionsState()

    var isLoading = true
    var account: FinanceAccount?
    var transactions: [FinanceTransaction] = []
    var total: Double = 0
}

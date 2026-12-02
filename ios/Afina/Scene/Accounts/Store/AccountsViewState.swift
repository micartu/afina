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

    /// where a credit card stands, `nil` for every other kind of account
    var creditPosition: CreditCardPosition? {
        account.creditPosition(balance: balance)
    }
}

struct AccountsViewState {
    static var initial = AccountsViewState()

    var isLoading = true
    var summaries: [AccountSummary] = []

    var isEmpty: Bool {
        !isLoading && summaries.isEmpty
    }

    /// The family a new account has to join: the one the cached accounts are in.
    /// The API service takes a `Guid`, so an empty value cannot be sent.
    var familyId: String {
        summaries.first(where: { !$0.account.familyId.isEmpty })?.account.familyId ?? ""
    }
}

struct AccountTransactionsState {
    static var initial = AccountTransactionsState()

    var isLoading = true
    var account: FinanceAccount?
    var transactions: [FinanceTransaction] = []
    /// sum of the operations, without the opening balance of the account
    var total: Double = 0

    /// what the account holds now: the opening balance plus every operation
    var balance: Double {
        (account?.initialBalance ?? 0) + total
    }

    /// where a credit card stands, `nil` for every other kind of account
    var creditPosition: CreditCardPosition? {
        account?.creditPosition(balance: balance)
    }
}
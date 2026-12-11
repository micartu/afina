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
    /// every cached account, the empty ones included
    var summaries: [AccountSummary] = []
    /// the web Accounts tab hides the accounts without a balance; this flips that
    var showEmptyAccounts = false

    /// what the list draws: the accounts that hold something, or every account
    /// once the toggle is on. A balance that only rounds to zero — money left over
    /// by imported operations — counts as empty too, so the cutoff is a fraction of
    /// a cent rather than an exact zero; a real debt stays visible.
    var visibleSummaries: [AccountSummary] {
        showEmptyAccounts ? summaries : summaries.filter { abs($0.balance) >= Self.emptyBalanceCutoff }
    }

    /// an account this close to zero holds nothing a person can use
    static let emptyBalanceCutoff = 0.001

    var isEmpty: Bool {
        !isLoading && summaries.isEmpty
    }

    /// there are accounts, but none of them holds anything worth listing
    var hasNoAccountsWithBalance: Bool {
        !isLoading && !summaries.isEmpty && visibleSummaries.isEmpty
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
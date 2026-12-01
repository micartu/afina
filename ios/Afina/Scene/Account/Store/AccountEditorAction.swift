//
//  AccountEditorAction.swift
//  Afina
//

import Caching
import Foundation

enum AccountEditorAction {
    case appeared
    case nameChanged(String)
    case kindChanged(AccountKind)
    case currencyChanged(String)
    case initialBalanceChanged(String)
    case creditLimitChanged(String)
    case save
    case delete
    case cancel
}

/// What the editor opens on: an existing account or nothing (a new one).
struct AccountEditorContext: Codable, Hashable, Identifiable {
    var id: String { account?.id ?? "new" }

    let account: FinanceAccount?
    /// used for a new account when no account was cached yet
    let fallbackFamilyId: String

    init(account: FinanceAccount?, fallbackFamilyId: String = "") {
        self.account = account
        self.fallbackFamilyId = fallbackFamilyId
    }
}
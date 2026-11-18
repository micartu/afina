//
//  AccountEditorState.swift
//  Afina
//

import Caching
import Foundation

struct AccountEditorState {
    var accountId = UUID().uuidString
    var isNew = true
    /// the family the account belongs to, taken from an already cached account
    var familyId = ""

    var name = ""
    var kind: AccountKind = .checking
    var currency = "EUR"
    var initialBalanceText = ""

    var isSaving = false

    var initialBalance: Double? {
        let normalized = initialBalanceText
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)
        // an empty balance is a new account without money yet
        if normalized.isEmpty { return 0 }
        return Double(normalized)
    }

    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !currency.isEmpty
            && initialBalance != nil
            && !isSaving
    }

    /// currencies the picker offers; the API service stores the code as free text
    static let currencies = ["EUR", "USD", "GBP", "CHF", "RUB", "GEL", "TRY", "AED"]
}

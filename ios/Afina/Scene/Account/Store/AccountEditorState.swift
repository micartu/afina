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
    /// the granted limit of a credit card; every other kind keeps it empty
    var creditLimitText = ""
    /// sum of the recorded transactions, so the credit card preview stays accurate
    /// while the opening balance is edited
    var transactionsTotal: Double = 0

    var isSaving = false

    var initialBalance: Double? {
        Self.amount(from: initialBalanceText, emptyValue: 0)
    }

    /// an empty field is a card without a recorded limit, a negative one is never valid
    var creditLimit: Double? {
        guard let value = Self.amount(from: creditLimitText, emptyValue: nil) else { return nil }
        return value < 0 ? nil : value
    }

    /// the limit is optional, but a value which cannot be read must not be saved
    var hasValidCreditLimit: Bool {
        creditLimitText.trimmingCharacters(in: .whitespaces).isEmpty || creditLimit != nil
    }

    /// what the account holds with the values currently typed in
    var balance: Double {
        (initialBalance ?? 0) + transactionsTotal
    }

    /// where the card stands with the typed limit, `nil` for every other kind
    var creditPosition: CreditCardPosition? {
        guard kind.isCreditCard else { return nil }
        return CreditCardPosition(limit: creditLimit, balance: balance)
    }

    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !currency.isEmpty
            && initialBalance != nil
            && hasValidCreditLimit
            && !isSaving
    }

    /// currencies the picker offers; the API service stores the code as free text
    static let currencies = ["EUR", "USD", "GBP", "CHF", "RUB", "GEL", "TRY", "AED"]

    /// `nil` when the text is not a number, `emptyValue` when the field is empty
    static func amount(from text: String, emptyValue: Double?) -> Double? {
        let normalized = text
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)
        if normalized.isEmpty { return emptyValue }
        return Double(normalized)
    }
}
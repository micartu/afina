//
//  TransactionEditorState.swift
//  Afina
//

import Caching
import Foundation

struct TransactionEditorState {
    var accounts: [FinanceAccount] = []
    /// family members the operation can be attributed to
    var users: [FinanceUser] = []
    var transactionId = UUID().uuidString
    var isNew = true

    var kind: TransactionKind = .expense
    /// always a positive number in the UI, the sign is defined by `kind`
    var amountText = ""
    var details = ""
    var date = Date()
    var accountId = ""
    var targetAccountId: String?
    /// who did the operation (`actorUserId` on the API service)
    var actorUserId: String?

    /// shown while a new family member is being added
    var isAddingUser = false
    var newUserName = ""

    var isSaving = false

    var amount: Double? {
        let normalized = amountText
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)
        guard let value = Double(normalized), value > 0 else { return nil }
        return value
    }

    var canSave: Bool {
        amount != nil && !accountId.isEmpty && !isSaving
    }

    var signedAmount: Double {
        guard let amount else { return 0 }
        return kind.signedAmount(amount)
    }

    var accountsById: [String: FinanceAccount] {
        Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
    }

    var actor: FinanceUser? {
        guard let actorUserId else { return nil }
        return users.first { $0.id == actorUserId }
    }

    var canAddUser: Bool {
        !newUserName.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

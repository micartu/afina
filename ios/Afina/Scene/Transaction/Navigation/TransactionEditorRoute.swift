//
//  TransactionEditorRoute.swift
//  Afina
//

import Caching
import Foundation

/// Either a new record or an existing one.
struct TransactionEditorContext: Codable, Hashable, Identifiable {
    var id: String
    /// nil means "create a new transaction"
    var transaction: FinanceTransaction?
    var preselectedAccountId: String

    static func new(accountId: String) -> TransactionEditorContext {
        TransactionEditorContext(id: UUID().uuidString, transaction: nil, preselectedAccountId: accountId)
    }

    static func edit(_ transaction: FinanceTransaction) -> TransactionEditorContext {
        TransactionEditorContext(
            id: transaction.id,
            transaction: transaction,
            preselectedAccountId: transaction.accountId
        )
    }
}

enum TransactionEditorRoute: Codable, Hashable, Identifiable {
    var id: String { String(describing: self) }

    case editor(TransactionEditorContext)
}

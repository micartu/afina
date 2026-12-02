//
//  ImportCoordinatorRoute.swift
//  Afina
//

import Foundation

enum ImportCoordinatorRoute: Codable, Hashable, Identifiable {
    var id: String { String(describing: self) }

    /// the review of a statement which was already read from a file
    case review(ImportReviewContext)
}

/// What the review screen needs to know about the file the user picked.
struct ImportReviewContext: Codable, Hashable, Identifiable {
    var id: String
    var provider: ImportProvider
    var statement: ParsedStatement
    /// the account the operations are written to
    var accountId: String

    init(provider: ImportProvider, statement: ParsedStatement, accountId: String) {
        self.id = UUID().uuidString
        self.provider = provider
        self.statement = statement
        self.accountId = accountId
    }
}
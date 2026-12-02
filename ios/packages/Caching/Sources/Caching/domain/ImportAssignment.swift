//
//  ImportAssignment.swift
//  Caching
//
//  What the user decided about the categories of imported statement rows.
//
//  An assignment is deliberately bank agnostic: it only keeps
//   * the provider of the file the row came from (`sber`, …),
//   * the normalized operation description the row was matched by,
//   * the category the user picked for it.
//
//  A parser for another bank therefore gets the remembered categories for free:
//  it only has to hand over the operation description of every row.
//

import Foundation

/// Normalization of the text an import assignment is looked up by.
///
/// The lookup is an exact comparison of the *whole* description, so the only
/// freedom is in the spelling: case, diacritics and runs of whitespace are
/// folded away, everything else has to match.
public enum ImportMatchKey {
    /// the comparison key of an operation description
    public static func normalize(_ text: String) -> String {
        text
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
    }

    /// the identifier of the assignment of `description` for `provider`
    public static func id(provider: String, description: String) -> String {
        provider + "|" + normalize(description)
    }
}

/// A category the user assigned to the operations described by `matchKey`.
public struct FinanceImportAssignment: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    /// the import the assignment was made in (`sber`, …)
    public var provider: String
    /// normalized operation description, see ``ImportMatchKey``
    public var matchKey: String
    /// the category the transactions are going to be filed under
    public var categoryId: String
    /// its name at the time of the assignment: the row still shows something
    /// when the category is gone from the cache
    public var categoryName: String
    public var updatedAt: Date

    public init(
        provider: String,
        matchKey: String,
        categoryId: String,
        categoryName: String,
        updatedAt: Date = Date()
    ) {
        self.id = provider + "|" + matchKey
        self.provider = provider
        self.matchKey = matchKey
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.updatedAt = updatedAt
    }

    /// the same assignment with another category
    public func reassigned(categoryId: String, categoryName: String) -> FinanceImportAssignment {
        FinanceImportAssignment(
            provider: provider,
            matchKey: matchKey,
            categoryId: categoryId,
            categoryName: categoryName,
            updatedAt: Date()
        )
    }
}
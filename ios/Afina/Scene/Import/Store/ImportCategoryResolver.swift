//
//  ImportCategoryResolver.swift
//  Afina
//
//  Which category an imported operation ends up in.
//
//  The rules, in the order they apply to a row:
//
//   1. what the user decided the last time a row with the same
//      "Описание операции" was imported (``FinanceImportAssignment``),
//   2. a category the user named after the whole description of the row,
//   3. otherwise the statement's own bucket, the category of the provider
//      marked as `КАТЕГОРИЯ`.
//
//  Only the description is matched, exactly and as a whole, because that is the
//  only field every bank statement carries and the only one a user can retype.
//

import Caching
import Foundation

/// The category a row is filed under and where that decision came from.
struct ImportCategoryChoice: Identifiable, Hashable, Sendable {
    enum Source: Hashable, Sendable {
        /// picked by the user in an earlier import of the same bank
        case remembered
        /// the name of a category matched the whole description of the row
        case matchedByName
        /// the bank's own `КАТЕГОРИЯ` bucket
        case providerDefault
        /// the user picked it in this import
        case chosen
    }

    var id: String
    var name: String
    var hexColor: String
    var source: Source

    /// the "КАТЕГОРИЯ" marker the review screen shows next to a bank bucket
    var isProviderBucket: Bool {
        source == .providerDefault
    }
}

enum ImportCategoryResolver {
    /// the choice for `row` out of the assignments of earlier imports and the categories of the cache
    static func resolve(
        row: ParsedStatementRow,
        provider: ImportProvider,
        categories: [FinanceCategory],
        assignments: [FinanceImportAssignment]
    ) -> ImportCategoryChoice {
        let key = ImportMatchKey.normalize(row.description)

        // 1. what the user decided before
        //    (an assignment of another bank describes another statement and is
        //    never applied, even when the store hands every assignment over)
        if let assignment = assignments.first(where: { $0.provider == provider.rawValue && $0.matchKey == key }),
           let category = categories.first(where: { $0.id == assignment.categoryId }) {
            return choice(category, source: .remembered)
        }

        // 2. a category the user named exactly like the operation
        //    (`Перевод в Gazprombank. Операция по счету ****4508`)
        if !key.isEmpty,
           let category = categories.first(where: { ImportMatchKey.normalize($0.name) == key }) {
            return choice(category, source: .matchedByName)
        }

        // 3. the bucket of the statement itself
        return providerBucket(provider)
    }

    /// the category every unmatched row falls into: the bank's `КАТЕГОРИЯ`
    static func providerBucket(_ provider: ImportProvider) -> ImportCategoryChoice {
        ImportCategoryChoice(
            id: provider.defaultCategoryId,
            name: provider.defaultCategoryName,
            hexColor: provider.defaultCategoryColor,
            source: .providerDefault
        )
    }

    /// a choice for a category of the cache the user picked by hand
    static func choice(
        _ category: FinanceCategory,
        source: ImportCategoryChoice.Source = .chosen
    ) -> ImportCategoryChoice {
        ImportCategoryChoice(
            id: category.id,
            name: category.name,
            hexColor: category.hexColor,
            source: source
        )
    }

    /// the choices the review screen offers for a row: the bank bucket, every
    /// category of the cache, and the one the row resolved to
    static func options(
        for row: ParsedStatementRow,
        provider: ImportProvider,
        categories: [FinanceCategory],
        assignments: [FinanceImportAssignment]
    ) -> [ImportCategoryChoice] {
        var options = categories
            // a category of another direction would contradict the amount
            .filter { $0.kind == (row.amount >= 0 ? .income : .expense) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map { choice($0) }

        options.insert(providerBucket(provider), at: 0)

        let current = resolve(
            row: row,
            provider: provider,
            categories: categories,
            assignments: assignments
        )
        if !options.contains(where: { $0.id == current.id }) {
            options.insert(current, at: 0)
        }
        return options
    }
}
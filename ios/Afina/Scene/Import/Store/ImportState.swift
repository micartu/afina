//
//  ImportState.swift
//  Afina
//

import Caching
import Foundation

/// One row of the statement as the review screen shows it: what the parser read
/// and which category it is going to be filed under.
struct ImportRow: Identifiable, Hashable {
    var id: String
    /// the operation as read from the file
    var parsed: ParsedStatementRow
    /// the category the row is imported with
    var choice: ImportCategoryChoice
    /// every category the picker offers for this row
    var options: [ImportCategoryChoice]
    /// `true` once the user picked the category of this row
    var isOverridden: Bool = false

    var dateText: String {
        parsed.date.formatted(date: .abbreviated, time: .shortened)
    }

    var descriptionText: String {
        parsed.description.isEmpty ? parsed.bankCategory : parsed.description
    }
}

struct ImportState {
    /// the operations of the file and the categories they go to
    var rows: [ImportRow] = []
    /// the account the operations are written to
    var accountName: String = ""
    var provider: ImportProvider = .sber
    /// how many rows were already filed under this category by an earlier import
    var rememberedCount = 0
    var isLoading = false
    var isImporting = false
    /// the categories the cache knows, the picker offers them
    var categories: [FinanceCategory] = []

    var totalIncome: Double {
        rows.filter { $0.parsed.amount > 0 }.reduce(0) { $0 + $1.parsed.amount }
    }

    var totalExpense: Double {
        abs(rows.filter { $0.parsed.amount < 0 }.reduce(0) { $0 + $1.parsed.amount })
    }

    /// how many rows the user filed by hand
    var overriddenCount: Int {
        rows.filter(\.isOverridden).count
    }

    var canImport: Bool {
        !rows.isEmpty && !isImporting && !isLoading
    }
}
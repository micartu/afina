//
//  ParsedStatement.swift
//  Afina
//
//  The bank agnostic result of reading a statement file.
//
//  A parser turns the file into ``ParsedStatement``; everything after that
//  (category assignment, the review screen, the cache write) only knows this
//  type, so a parser for another bank is a single new file.
//

import Foundation

/// One operation of a statement, exactly as the file describes it.
struct ParsedStatementRow: Codable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    /// date and time of the operation in the bank's time zone
    var date: Date
    /// the bank's own category column (`КАТЕГОРИЯ` in a Sber statement)
    var bankCategory: String
    /// the operation description (`Описание операции`), the field an import
    /// assignment is matched by
    var description: String
    /// positive for money in, negative for money out
    var amount: Double
    /// the balance after the operation, when the statement reports it
    var balance: Double?
    var authorizationCode: String?
}

/// A statement read from a file: the account it belongs to and its operations.
struct ParsedStatement: Codable, Hashable, Sendable {
    /// the identifier of the parser which produced it (`sber`, …)
    var providerId: String
    /// the account the operations belong to, as the statement names it
    var accountLabel: String
    var accountNumber: String?
    var ownerName: String?
    var currencyCode: String
    var periodStart: Date?
    var periodEnd: Date?
    var openingBalance: Double?
    var closingBalance: Double?
    /// the totals the statement declares, used to notice a misread file
    var declaredIncome: Double?
    var declaredExpense: Double?
    var rows: [ParsedStatementRow]

    /// the sums of the rows the parser actually read
    var income: Double {
        rows.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
    }

    var expense: Double {
        abs(rows.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount })
    }

    /// `true` when the rows add up to the totals printed in the statement,
    /// `nil` when the statement does not declare them
    var matchesDeclaredTotals: Bool? {
        guard let declaredIncome, let declaredExpense else { return nil }
        return abs(declaredIncome - income) < 0.01 && abs(declaredExpense - expense) < 0.01
    }
}

// MARK: - errors

enum StatementImportError: LocalizedError {
    case unreadableFile
    case noOperationsFound
    case emptyAccount

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return L10n.t("import.error.unreadable")
        case .noOperationsFound:
            return L10n.t("import.error.noOperations")
        case .emptyAccount:
            return L10n.t("import.error.noAccount")
        }
    }
}
//
//  ImportProvider.swift
//  Afina
//
//  The banks the app can read a statement from.
//
//  A provider is what the Settings picker shows and what the import flow uses
//  to turn a file into operations. Supporting another bank means adding a case
//  here and a parser next to ``SberStatementParser``.
//

import Foundation
import UniformTypeIdentifiers

enum ImportProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case sber

    var id: String { rawValue }

    /// the name the picker shows; a bank name is a proper noun, so it is not translated
    var title: String {
        switch self {
        case .sber: return "Sber"
        }
    }

    /// the category every operation falls into until the user says otherwise
    var defaultCategoryName: String {
        switch self {
        case .sber: return "SBER"
        }
    }

    /// The id of that category in the cache.
    ///
    /// A category id travels to the API service as a `Guid`, so the bucket of a
    /// bank needs a real one. The sixteen bytes spell the bank name, which keeps
    /// the id stable between installs and readable in a log while still being a
    /// value the server can parse.
    var defaultCategoryId: String {
        ImportGuid.make(from: "afinabank\(rawValue)")
    }

    var defaultCategoryColor: String {
        switch self {
        case .sber: return "#21A038"
        }
    }

    /// the file kinds the picker offers
    var contentTypes: [UTType] {
        switch self {
        case .sber: return [.pdf]
        }
    }

    /// reads the operations of the statement at `url`
    func parse(url: URL) throws -> ParsedStatement {
        switch self {
        case .sber:
            let lines = try PDFLines.lines(at: url)
            return try SberStatementParser().parse(lines: lines)
        }
    }
}
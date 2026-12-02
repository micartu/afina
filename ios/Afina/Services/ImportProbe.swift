//
//  ImportProbe.swift
//  Afina
//
//  Runs the import of a statement without the file picker, so the parser, the
//  category resolver and the write path can be checked in the Simulator.
//
//  Enabled only with the `-afina-importprobe` launch argument in a debug build.
//

import AfinaNet
import Caching
import Foundation

extension DebugSeeder {
    /// `-afina-importprobe` reads the statement named by `AFINA_IMPORT_PDF`,
    /// files it the way the review screen does and reports what landed in the
    /// cache, so the import can be proved without driving the file picker.
    static var isImportProbe: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-afina-importprobe")
        #else
        false
        #endif
    }

    static func runImportProbe(cache: FinanceCache) async {
        #if DEBUG
        // the statement is a real bank document, so it is not part of the app:
        // `AFINA_IMPORT_PDF` points at a copy pushed into the container
        guard let path = ProcessInfo.processInfo.environment["AFINA_IMPORT_PDF"] else {
            print("[import] FAIL AFINA_IMPORT_PDF is not set")
            return
        }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            print("[import] FAIL no statement at \(path)")
            return
        }
        do {
            let lines = try PDFLines.lines(at: url)
            let statement = try SberStatementParser().parse(lines: lines)
            print("[import] parsed rows=\(statement.rows.count) income=\(statement.income) expense=\(statement.expense)")
            print("[import] totals match=\(statement.matchesDeclaredTotals) account=\(statement.accountNumber ?? "nil")")

            let provider = ImportProvider.sber
            let categories = await cache.loadCategories()
            let assignments = await cache.loadImportAssignments(provider: provider.rawValue)

            let choices = statement.rows.map { row in
                ImportCategoryResolver.resolve(
                    row: row,
                    provider: provider,
                    categories: categories,
                    assignments: assignments
                )
            }
            let remembered = choices.filter { $0.source == .remembered }.count
            let matched = choices.filter { $0.source == .matchedByName }.count
            let bucket = choices.filter { $0.source == .providerDefault }.count
            print("[import] categories remembered=\(remembered) matched=\(matched) bucket=\(bucket)")

            // the write half of the review screen
            let fallback = ImportCategoryResolver.providerBucket(provider)
            let known = Set(await cache.loadCategories().map(\.id))
            if choices.contains(where: { $0.id == fallback.id }), !known.contains(fallback.id) {
                await cache.save(category: FinanceCategory(
                    id: fallback.id,
                    name: fallback.name,
                    hexColor: fallback.hexColor,
                    kind: .expense
                ))
                print("[import] created the bucket \(fallback.name)")
            }

            let accounts = await cache.loadAccounts()
            guard let account = accounts.first else {
                print("[import] FAIL no account to file the statement under")
                return
            }
            let before = await cache.loadTransactions().count

            var transactions = [FinanceTransaction]()
            for (row, choice) in zip(statement.rows, choices) {
                transactions.append(FinanceTransaction(
                    id: UUID().uuidString,
                    accountId: account.id,
                    categoryId: choice.id,
                    actorUserId: nil,
                    amount: row.amount,
                    date: row.date,
                    details: row.description,
                    kind: row.amount >= 0 ? .income : .expense
                ))
            }
            await cache.save(transactions: transactions)

            for (row, choice) in zip(statement.rows, choices) {
                let key = ImportMatchKey.normalize(row.description)
                guard !key.isEmpty else { continue }
                await cache.save(importAssignment: FinanceImportAssignment(
                    provider: provider.rawValue,
                    matchKey: key,
                    categoryId: choice.id,
                    categoryName: choice.name
                ))
            }

            let after = await cache.loadTransactions().count
            let stored = await cache.loadImportAssignments(provider: provider.rawValue)
            print("[import] transactions \(before) -> \(after), assignments stored=\(stored.count)")

            // a second pass must now find every operation remembered
            let freshCategories = await cache.loadCategories()
            let freshAssignments = await cache.loadImportAssignments(provider: provider.rawValue)
            let again = statement.rows.map { row in
                ImportCategoryResolver.resolve(
                    row: row,
                    provider: provider,
                    categories: freshCategories,
                    assignments: freshAssignments
                )
            }
            let nowRemembered = again.filter { $0.source == .remembered }.count
            print("[import] second pass remembered=\(nowRemembered)/\(again.count)")
        } catch {
            print("[import] FAIL \(error)")
        }
        #endif
    }
}

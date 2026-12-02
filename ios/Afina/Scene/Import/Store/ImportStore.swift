//
//  ImportStore.swift
//  Afina
//
//  The review screen of an import: one row per operation of the statement, each
//  with the category it is going to be filed under.
//
//  Nothing is written to the cache until the user confirms, so cancelling an
//  import leaves no trace. On confirm the rows become ``FinanceTransaction``s of
//  the account the statement belongs to and the picked categories are remembered
//  for the next import of the same bank.
//

import AfinaNet
import Caching
import Combine
import SwiftUI

final class ImportStore: Store, ObservableObject {
    @MainActor @Published var state = ImportState()

    private let coordinator: ImportCoordinator
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let accountId: String
    private let statement: ParsedStatement
    private let provider: ImportProvider

    @MainActor
    init(
        coordinator: ImportCoordinator,
        cache: FinanceCache,
        api: FinanceApiService,
        statement: ParsedStatement,
        provider: ImportProvider,
        accountId: String
    ) {
        self.coordinator = coordinator
        self.cache = cache
        self.api = api
        self.statement = statement
        self.provider = provider
        self.accountId = accountId
        state.provider = provider
        state.isLoading = true
    }
}

// MARK: - Actions

extension ImportStore {
    @MainActor func send(_ action: ImportAction) {
        switch action {
        case .appeared:
            load()

        case let .categoryChanged(rowId, choice):
            guard let index = state.rows.firstIndex(where: { $0.id == rowId }) else { return }
            state.rows[index].choice = choice
            state.rows[index].isOverridden = true

        case .confirmTapped:
            confirm()

        case .cancelTapped:
            coordinator.dismissScreen()
        }
    }
}

// MARK: - Private

private extension ImportStore {
    @MainActor func load() {
        let provider = provider
        Task { [cache, weak self] in
            async let categories = cache.loadCategories()
            async let assignments = cache.loadImportAssignments(provider: provider.rawValue)
            let (storedCategories, storedAssignments) = await (categories, assignments)

            guard let self else { return }
            self.state.categories = storedCategories
            self.state.accountName = self.statement.accountLabel

            self.state.rows = self.statement.rows.map { row in
                let choice = ImportCategoryResolver.resolve(
                    row: row,
                    provider: self.provider,
                    categories: storedCategories,
                    assignments: storedAssignments
                )
                return ImportRow(
                    id: row.id,
                    parsed: row,
                    choice: choice,
                    options: ImportCategoryResolver.options(
                        for: row,
                        provider: self.provider,
                        categories: storedCategories,
                        assignments: storedAssignments
                    )
                )
            }
            self.state.rememberedCount = self.state.rows
                .filter { $0.choice.source == .remembered || $0.choice.source == .matchedByName }
                .count
            self.state.isLoading = false
        }
    }

    /// Writes the operations of the statement and remembers the categories.
    @MainActor func confirm() {
        guard state.canImport else { return }
        state.isImporting = true

        let rows = state.rows
        let provider = provider
        let accountId = accountId

        Task { [cache, api, weak self] in
            // a category the statement falls back to has to exist before the
            // transactions can point at it
            let fallback = ImportCategoryResolver.providerBucket(provider)
            let used = rows.reduce(into: Set<String>()) { $0.insert($1.choice.id) }
            var known = Set(await cache.loadCategories().map(\.id))

            if used.contains(fallback.id), !known.contains(fallback.id) {
                await cache.save(category: FinanceCategory(
                    id: fallback.id,
                    name: fallback.name,
                    hexColor: fallback.hexColor,
                    kind: .expense
                ))
                known.insert(fallback.id)
            }

            var transactions = [FinanceTransaction]()
            for row in rows {
                transactions.append(FinanceTransaction(
                    id: UUID().uuidString,
                    accountId: accountId,
                    categoryId: row.choice.id,
                    actorUserId: nil,
                    amount: row.parsed.amount,
                    date: row.parsed.date,
                    details: row.descriptionText,
                    kind: row.parsed.amount >= 0 ? .income : .expense
                ))
            }
            await cache.save(transactions: transactions)

            // the decision is stored apart from the transactions, so the next
            // import of the same bank files the same operations by itself
            for row in rows {
                let key = ImportMatchKey.normalize(row.parsed.description)
                guard !key.isEmpty else { continue }
                await cache.save(importAssignment: FinanceImportAssignment(
                    provider: provider.rawValue,
                    matchKey: key,
                    categoryId: row.choice.id,
                    categoryName: row.choice.name
                ))
            }

            _ = api
            guard let self else { return }
            self.state.isImporting = false
            self.coordinator.didFinish(imported: transactions.count)
        }
    }
}
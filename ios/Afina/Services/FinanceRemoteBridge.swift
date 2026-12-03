//
//  FinanceRemoteBridge.swift
//  Afina
//

import Caching
import Foundation
import AfinaNet

/// Adapts the callback based API client to the async `FinanceRemoteService`
/// protocol used by the sync engine, which drives it from a background queue.
/// It is also the `FinanceRemoteWiper` of the settings tab: the "delete my data"
/// choice needs the same client behind an async call.
nonisolated final class FinanceRemoteBridge: FinanceRemoteService, FinanceRemoteWiper, @unchecked Sendable {
    private let api: FinanceApiService

    init(api: FinanceApiService) {
        self.api = api
    }

    nonisolated func fetchUsers() async throws -> [FinanceUser] {
        let dtos = try await withCheckedThrowingContinuation { continuation in
            api.getUsers { continuation.resume(with: $0) }
        }
        return dtos.map { dto in
            FinanceUser(
                id: dto.id,
                familyId: dto.familyId,
                email: dto.email,
                displayName: dto.displayName
            )
        }
    }

    nonisolated func fetchAccounts() async throws -> [FinanceAccount] {
        let dtos = try await withCheckedThrowingContinuation { continuation in
            api.getAccounts { continuation.resume(with: $0) }
        }
        return dtos.map { dto in
            FinanceAccount(
                id: dto.id,
                familyId: dto.familyId,
                name: dto.name,
                kind: AccountKind(apiValue: dto.type.kindName),
                currency: dto.currency,
                initialBalance: dto.initialBalance,
                creditLimit: dto.creditLimit
            )
        }
    }

    nonisolated func fetchCategories() async throws -> [FinanceCategory] {
        let dtos = try await withCheckedThrowingContinuation { continuation in
            api.getCategories { continuation.resume(with: $0) }
        }
        return dtos.map { dto in
            FinanceCategory(
                id: dto.id,
                name: dto.name,
                hexColor: dto.hexColor,
                kind: TransactionKind(rawValue: dto.type.kindName) ?? .expense
            )
        }
    }

    func fetchTransactions() async throws -> [FinanceTransaction] {
        let dtos = try await withCheckedThrowingContinuation { continuation in
            api.getTransactions { continuation.resume(with: $0) }
        }
        return dtos.map(\.asLocal)
    }

    func create(_ transaction: FinanceTransaction) async throws -> FinanceTransaction {
        try await send(transaction, using: api.createTransaction)
    }

    func update(_ transaction: FinanceTransaction) async throws -> FinanceTransaction {
        try await send(transaction, using: api.updateTransaction)
    }

    func deleteTransaction(id: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            api.deleteTransaction(id: id) { result in
                continuation.resume(with: result)
            }
        }
    }

    nonisolated func deleteAllData() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            api.deleteAllData { result in
                continuation.resume(with: result)
            }
        }
    }

    private func send(
        _ transaction: FinanceTransaction,
        using call: (TransactionDto, @escaping (Result<TransactionDto, Error>) -> Void) -> Void
    ) async throws -> FinanceTransaction {
        let dto = TransactionDto(transaction)
        let result = try await withCheckedThrowingContinuation { continuation in
            call(dto) { continuation.resume(with: $0) }
        }
        // the server is the source of truth for ids, keep the local id when it echoes ours
        return result.asLocal
    }
}

extension TransactionDto {
    /// `nonisolated` keeps the DTO conversion usable from the background sync queue.
    nonisolated var asLocal: FinanceTransaction {
        FinanceTransaction(
            id: id,
            accountId: accountId,
            categoryId: categoryId,
            actorUserId: actorUserId,
            amount: amount,
            date: date,
            details: description,
            kind: TransactionKind(rawValue: type.kindName) ?? .expense,
            targetAccountId: targetAccountId,
            isDirty: false
        )
    }

    nonisolated init(_ transaction: FinanceTransaction) {
        self.init(
            id: transaction.id,
            accountId: transaction.accountId,
            categoryId: transaction.categoryId,
            actorUserId: transaction.actorUserId,
            amount: transaction.amount,
            date: transaction.date,
            description: transaction.details,
            type: ApiTransactionType(kindName: transaction.kind.apiValue) ?? .expense,
            targetAccountId: transaction.targetAccountId
        )
    }
}

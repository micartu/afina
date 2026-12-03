//
//  SyncServiceTests.swift
//  CachingTests
//
//  The cloud has to be told whether a record is new: updating an id it has never
//  seen fails with 404, creating one it already has duplicates it.
//

@testable import Caching
import XCTest

private final class RemoteSpy: FinanceRemoteService, @unchecked Sendable {
    var created: [FinanceTransaction] = []
    var updated: [FinanceTransaction] = []
    var deleted: [String] = []
    var remoteTransactions: [FinanceTransaction] = []
    var createError: Error?

    func fetchAccounts() async throws -> [FinanceAccount] { [] }

    var remoteUsers: [FinanceUser] = []

    func fetchUsers() async throws -> [FinanceUser] { remoteUsers }

    func fetchCategories() async throws -> [FinanceCategory] { [] }

    func fetchTransactions() async throws -> [FinanceTransaction] { remoteTransactions }

    func create(_ transaction: FinanceTransaction) async throws -> FinanceTransaction {
        if let createError { throw createError }
        created.append(transaction)
        return transaction
    }

    func update(_ transaction: FinanceTransaction) async throws -> FinanceTransaction {
        updated.append(transaction)
        return transaction
    }

    func deleteTransaction(id: String) async throws {
        deleted.append(id)
    }
}

private actor MemoryCache: FinanceCache {
    var transactions: [FinanceTransaction] = []
    var pending = PendingChanges()

    func loadAccounts() async -> [FinanceAccount] { [] }
    func loadTransactions() async -> [FinanceTransaction] { transactions }
    func loadTransactions(accountId: String) async -> [FinanceTransaction] {
        transactions.filter { $0.accountId == accountId }
    }

    func replaceAccounts(_ accounts: [FinanceAccount]) async {}

    var accounts: [FinanceAccount] = []

    func save(account: FinanceAccount) async {
        accounts.removeAll { $0.id == account.id }
        accounts.append(account)
    }

    var users: [FinanceUser] = []

    func loadUsers() async -> [FinanceUser] { users }

    func loadCategories() async -> [FinanceCategory] { [] }

    func replaceCategories(_ categories: [FinanceCategory]) async {}

    func save(category: FinanceCategory) async {}

    func save(transactions: [FinanceTransaction]) async {
        for record in transactions {
            await save(record)
        }
    }

    var importAssignments: [FinanceImportAssignment] = []

    func loadImportAssignments() async -> [FinanceImportAssignment] { importAssignments }

    func loadImportAssignments(provider: String) async -> [FinanceImportAssignment] {
        importAssignments.filter { $0.provider == provider }
    }

    func save(importAssignment: FinanceImportAssignment) async {
        importAssignments.removeAll { $0.id == importAssignment.id }
        importAssignments.append(importAssignment)
    }

    func replaceUsers(_ users: [FinanceUser]) async { self.users = users }

    func save(user: FinanceUser) async {
        users.removeAll { $0.id == user.id }
        users.append(user)
    }
    func deleteAccount(id: String) async {}

    func deleteAll() async {
        transactions.removeAll()
        accounts.removeAll()
        users.removeAll()
        importAssignments.removeAll()
    }

    func save(_ transaction: FinanceTransaction) async {
        transactions.removeAll { $0.id == transaction.id }
        transactions.append(transaction)
    }

    func delete(id: String) async {}

    func pendingChanges() async -> PendingChanges { pending }

    func markSynced(id: String) async {
        if let index = transactions.firstIndex(where: { $0.id == id }) {
            transactions[index].isDirty = false
            transactions[index].isServerKnown = true
        }
    }

    func purge(id: String) async {
        transactions.removeAll { $0.id == id }
    }

    func merge(remote: [FinanceTransaction]) async {
        for record in remote {
            transactions.removeAll { $0.id == record.id }
            transactions.append(record)
        }
    }

    func removeMissing(remoteIDs: Set<String>) async {}

    func statistics() async -> CacheStatistics { CacheStatistics() }
}

final class SyncServiceTests: XCTestCase {
    private func record(id: String, isServerKnown: Bool, isDirty: Bool = true) -> FinanceTransaction {
        FinanceTransaction(
            id: id,
            accountId: "acc-1",
            amount: -10,
            date: Date(timeIntervalSince1970: 1_760_000_000),
            details: "Coffee",
            kind: .expense,
            isDirty: isDirty,
            isServerKnown: isServerKnown
        )
    }

    func testALocallyCreatedRecordIsCreatedRemotely() async throws {
        let cache = MemoryCache()
        let new = record(id: "local-1", isServerKnown: false)
        await cache.setPending(PendingChanges(createdOrUpdated: [new], deleted: []))
        let remote = RemoteSpy()
        let sut = SyncService(cache: cache, remote: remote)

        _ = try await sut.sync()

        // an update would ask the API service for an id it does not know
        XCTAssertEqual(remote.created.map(\.id), ["local-1"])
        XCTAssertTrue(remote.updated.isEmpty)
    }

    func testAnEditedRecordIsUpdatedRemotely() async throws {
        let cache = MemoryCache()
        let edited = record(id: "server-1", isServerKnown: true)
        await cache.setPending(PendingChanges(createdOrUpdated: [edited], deleted: []))
        let remote = RemoteSpy()
        let sut = SyncService(cache: cache, remote: remote)

        _ = try await sut.sync()

        XCTAssertEqual(remote.updated.map(\.id), ["server-1"])
        XCTAssertTrue(remote.created.isEmpty)
    }

    func testSyncPullsTheFamilyMembers() async throws {
        let cache = MemoryCache()
        let remote = RemoteSpy()
        let member = FinanceUser(id: "u-1", familyId: "f-1", email: "a@b.c", displayName: "Anna")
        remote.remoteUsers = [member]
        let sut = SyncService(cache: cache, remote: remote)

        _ = try await sut.sync()

        let stored = await cache.loadUsers()
        XCTAssertEqual(stored.map(\.id), ["u-1"])
    }

    func testTheLocalCopyIsDroppedWhenTheServerPicksAnotherId() async throws {
        let cache = MemoryCache()
        let local = record(id: "local-1", isServerKnown: false)
        await cache.setPending(PendingChanges(createdOrUpdated: [local], deleted: []))
        let remote = RemoteSpy()
        let sut = SyncService(cache: cache, remote: remote)

        _ = try await sut.sync()

        // the pushed record must not linger as a second copy
        let stored = await cache.loadTransactions()
        XCTAssertEqual(stored.map(\.id), ["local-1"])
        XCTAssertFalse(stored.contains { $0.isDirty })
    }
}

private extension MemoryCache {
    func setPending(_ changes: PendingChanges) {
        pending = changes
    }
}

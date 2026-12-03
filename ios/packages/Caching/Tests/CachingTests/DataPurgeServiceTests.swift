//
//  DataPurgeServiceTests.swift
//  CachingTests
//
//  Deleting data has two very different meanings for the user: "forget it here"
//  and "delete it on the server too". The second one has to reach the server
//  before the cache is dropped, otherwise a failed request would leave the app
//  empty while the records still live in the cloud.
//

@testable import Caching
import XCTest

private final class WiperSpy: FinanceRemoteWiper, @unchecked Sendable {
    var calls = 0
    var error: Error?

    func deleteAllData() async throws {
        calls += 1
        if let error { throw error }
    }
}

private actor CountingCache: FinanceCache {
    var cleared = 0

    func loadAccounts() async -> [FinanceAccount] { [] }
    func loadTransactions() async -> [FinanceTransaction] { [] }
    func loadTransactions(accountId: String) async -> [FinanceTransaction] { [] }
    func replaceAccounts(_ accounts: [FinanceAccount]) async {}
    func loadUsers() async -> [FinanceUser] { [] }
    func replaceUsers(_ users: [FinanceUser]) async {}
    func save(user: FinanceUser) async {}
    func loadCategories() async -> [FinanceCategory] { [] }
    func replaceCategories(_ categories: [FinanceCategory]) async {}
    func save(category: FinanceCategory) async {}
    func loadImportAssignments() async -> [FinanceImportAssignment] { [] }
    func loadImportAssignments(provider: String) async -> [FinanceImportAssignment] { [] }
    func save(importAssignment: FinanceImportAssignment) async {}
    func save(account: FinanceAccount) async {}
    func deleteAccount(id: String) async {}
    func save(_ transaction: FinanceTransaction) async {}
    func save(transactions: [FinanceTransaction]) async {}
    func delete(id: String) async {}
    func pendingChanges() async -> PendingChanges { PendingChanges() }
    func markSynced(id: String) async {}
    func purge(id: String) async {}
    func merge(remote: [FinanceTransaction]) async {}
    func removeMissing(remoteIDs: Set<String>) async {}
    func statistics() async -> CacheStatistics { .empty }

    func deleteAll() async {
        cleared += 1
    }
}

private struct Boom: Error {}

final class DataPurgeServiceTests: XCTestCase {
    private func make() -> (DataPurgeService, CountingCache, WiperSpy) {
        let cache = CountingCache()
        let remote = WiperSpy()
        return (DataPurgeService(cache: cache, remote: remote), cache, remote)
    }

    func testClearingTheCacheLeavesTheServerAlone() async throws {
        let (sut, cache, remote) = make()

        try await sut.purge(.localCache)

        let cleared = await cache.cleared
        XCTAssertEqual(cleared, 1)
        XCTAssertEqual(remote.calls, 0)
    }

    func testDeletingEverythingWipesTheServerAndTheCache() async throws {
        let (sut, cache, remote) = make()

        try await sut.purge(.everything)

        XCTAssertEqual(remote.calls, 1)
        let cleared = await cache.cleared
        XCTAssertEqual(cleared, 1)
    }

    func testWhenTheServerRefusesTheCacheIsKept() async {
        let (sut, cache, remote) = make()
        remote.error = Boom()

        do {
            try await sut.purge(.everything)
            XCTFail("the wipe should have failed")
        } catch {
            let cleared = await cache.cleared
            XCTAssertEqual(cleared, 0, "a failed wipe must not empty the device")
        }
    }
}

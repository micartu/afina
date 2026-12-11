@testable import Caching
import XCTest

/// Exercises the local-first finance repository: every change has to be visible
/// immediately and kept as "pending" until it is pushed to the API service.
final class FinanceCacheTests: XCTestCase {
    private var cache: CoreDataFinanceCache!

    override func setUp() {
        super.setUp()
        cache = CoreDataFinanceCache(storage: Caching.Module.initializeInMemory())
    }

    private func account(id: String = "acc-1") -> FinanceAccount {
        FinanceAccount(
            id: id,
            familyId: "fam-1",
            name: "Main",
            kind: .checking,
            currency: "EUR",
            initialBalance: 100
        )
    }

    private func transaction(
        id: String = UUID().uuidString,
        amount: Double = -10,
        kind: TransactionKind = .expense,
        details: String = "Coffee",
        date: Date = Date()
    ) -> FinanceTransaction {
        FinanceTransaction(
            id: id,
            accountId: "acc-1",
            amount: amount,
            date: date,
            details: details,
            kind: kind
        )
    }

    // MARK: accounts

    func testReplaceAccountsKeepsLatestValues() async {
        await cache.replaceAccounts([account()])
        var updated = account()
        updated.name = "Renamed"
        await cache.replaceAccounts([updated])

        let stored = await cache.loadAccounts()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.name, "Renamed")
    }

    func testDeleteAccountRemovesItsTransactions() async {
        await cache.replaceAccounts([account()])
        await cache.save(transaction())

        await cache.deleteAccount(id: "acc-1")

        let transactions = await cache.loadTransactions()
        let accounts = await cache.loadAccounts()
        XCTAssertTrue(transactions.isEmpty)
        XCTAssertTrue(accounts.isEmpty)
    }

    // MARK: transactions

    func testSavedTransactionIsVisibleAndPending() async {
        await cache.replaceAccounts([account()])
        let item = transaction()
        await cache.save(item)

        let visible = await cache.loadTransactions()
        let pending = await cache.pendingChanges()

        XCTAssertEqual(visible.count, 1)
        XCTAssertEqual(visible.first?.details, "Coffee")
        XCTAssertEqual(pending.createdOrUpdated.count, 1)
        XCTAssertTrue(pending.deleted.isEmpty)
    }

    func testEditingAStoredTransactionOverwritesIt() async {
        let id = UUID().uuidString
        await cache.save(transaction(id: id))
        var edited = transaction(id: id, details: "Coffee with milk")
        edited.amount = -12.5
        await cache.save(edited)

        let stored = await cache.loadTransactions()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.amount, -12.5)
        XCTAssertEqual(stored.first?.details, "Coffee with milk")
    }

    func testDeletingASyncedTransactionHidesItAndQueuesTheRemoval() async {
        let id = UUID().uuidString
        await cache.merge(remote: [RemoteTransaction(transaction(id: id)).asLocal])

        await cache.delete(id: id)

        let visible = await cache.loadTransactions()
        let pending = await cache.pendingChanges()
        XCTAssertTrue(visible.isEmpty)
        XCTAssertEqual(pending.deleted.map(\.id), [id])
    }

    func testDeletingANeverSyncedTransactionRemovesItCompletely() async {
        let item = transaction()
        await cache.save(item)

        await cache.delete(id: item.id)

        let pending = await cache.pendingChanges()
        let visible = await cache.loadTransactions()
        XCTAssertTrue(visible.isEmpty)
        XCTAssertTrue(pending.isEmpty)
    }

    func testMarkSyncedClearsPendingChanges() async {
        let item = transaction()
        await cache.save(item)

        await cache.markSynced(id: item.id)

        let pending = await cache.pendingChanges()
        let visible = await cache.loadTransactions()
        XCTAssertTrue(pending.isEmpty)
        XCTAssertEqual(visible.count, 1)
    }

    func testPurgeRemovesTheRecord() async {
        let item = transaction()
        await cache.save(item)

        await cache.purge(id: item.id)

        let visible = await cache.loadTransactions()
        XCTAssertTrue(visible.isEmpty)
    }

    // MARK: merging

    func testMergeInsertsRemoteRecords() async {
        let remote = [transaction(id: "r-1"), transaction(id: "r-2")].map { RemoteTransaction($0).asLocal }

        await cache.merge(remote: remote)

        let stored = await cache.loadTransactions()
        let pending = await cache.pendingChanges()
        XCTAssertEqual(Set(stored.map(\.id)), ["r-1", "r-2"])
        XCTAssertTrue(pending.isEmpty)
    }

    func testMergeDoesNotOverwriteLocalEdits() async {
        let id = "shared"
        let local = transaction(id: id, details: "Edited offline")
        await cache.save(local)

        var remote = transaction(id: id, details: "Server version")
        remote.amount = 999
        await cache.merge(remote: [RemoteTransaction(remote).asLocal])

        let stored = await cache.loadTransactions()
        XCTAssertEqual(stored.first?.details, "Edited offline")
        XCTAssertNotEqual(stored.first?.amount, 999)
    }

    func testRemoveMissingDropsUntouchedRemoteRecordsOnly() async {
        await cache.merge(remote: [
            RemoteTransaction(transaction(id: "keep")).asLocal,
            RemoteTransaction(transaction(id: "gone")).asLocal
        ])
        await cache.save(transaction(id: "local"))

        await cache.removeMissing(remoteIDs: ["keep"])

        let ids = Set(await cache.loadTransactions().map(\.id))
        XCTAssertEqual(ids, ["keep", "local"])
    }

    // MARK: querying

    /// the screens list the newest operation first, down to the second; the
    /// cache's day-granular sort key alone cannot order operations of one day
    func testTransactionsComeBackNewestFirst() async {
        await cache.replaceAccounts([account()])
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let older = calendar.date(byAdding: .day, value: -2, to: day)!
        let sameDayMorning = calendar.date(byAdding: .hour, value: -3, to: day)!
        let sameDayNoon = calendar.date(byAdding: .hour, value: 2, to: day)!

        await cache.save(transaction(id: "old", date: older))
        await cache.save(transaction(id: "noon", date: sameDayNoon))
        await cache.save(transaction(id: "morning", date: sameDayMorning))

        let visible = await cache.loadTransactions()
        XCTAssertEqual(visible.map(\.id), ["noon", "morning", "old"])

        let perAccount = await cache.loadTransactions(accountId: "acc-1")
        XCTAssertEqual(perAccount.map(\.id), ["noon", "morning", "old"])
    }

    func testTransactionsCanBeFilteredByAccount() async {
        await cache.replaceAccounts([account(id: "acc-1"), account(id: "acc-2")])
        await cache.merge(remote: [
            RemoteTransaction(transaction(id: "a")).asLocal,
            RemoteTransaction(FinanceTransaction(
                id: "b",
                accountId: "acc-2",
                amount: -5,
                date: Date(),
                details: "Bus",
                kind: .expense
            )).asLocal
        ])

        let first = await cache.loadTransactions(accountId: "acc-1")
        let second = await cache.loadTransactions(accountId: "acc-2")
        XCTAssertEqual(first.map(\.id), ["a"])
        XCTAssertEqual(second.map(\.id), ["b"])
    }

    func testStatisticsSummarisesTheCache() async {
        await cache.replaceAccounts([account()])
        await cache.merge(remote: [
            RemoteTransaction(transaction(id: "i", amount: 500, kind: .income)).asLocal,
            RemoteTransaction(transaction(id: "e", amount: -20, kind: .expense)).asLocal
        ])
        await cache.save(transaction(id: "t", amount: 10, kind: .transfer))

        let stats = await cache.statistics()

        XCTAssertEqual(stats.totalTransactions, 3)
        XCTAssertEqual(stats.incomeTransactions, 1)
        XCTAssertEqual(stats.expenseTransactions, 1)
        XCTAssertEqual(stats.transferTransactions, 1)
        XCTAssertEqual(stats.accounts, 1)
        XCTAssertEqual(stats.pending, 1)
    }

    // MARK: import assignments

    /// The categories picked while importing a statement live in their own table:
    /// they must survive a re-import and must not be touched by the sync.
    func testAnImportAssignmentIsRememberedPerProvider() async {
        await cache.save(importAssignment: FinanceImportAssignment(
            provider: "sber",
            matchKey: "перевод в gazprombank. операция по счету ****4508",
            categoryId: "cat-1",
            categoryName: "Transfers"
        ))
        await cache.save(importAssignment: FinanceImportAssignment(
            provider: "other",
            matchKey: "same description",
            categoryId: "cat-2",
            categoryName: "Other"
        ))

        let sber = await cache.loadImportAssignments(provider: "sber")
        let all = await cache.loadImportAssignments()
        XCTAssertEqual(sber.map(\.categoryId), ["cat-1"], "the provider filter lost the assignment")
        XCTAssertEqual(all.count, 2, "an assignment of another provider leaked away")
    }

    func testSavingAnAssignmentTwiceReplacesIt() async {
        await cache.save(importAssignment: FinanceImportAssignment(
            provider: "sber",
            matchKey: "перевод в gazprombank",
            categoryId: "cat-1",
            categoryName: "Transfers"
        ))
        await cache.save(importAssignment: FinanceImportAssignment(
            provider: "sber",
            matchKey: "перевод в gazprombank",
            categoryId: "cat-2",
            categoryName: "Bank fees"
        ))

        let stored = await cache.loadImportAssignments()
        XCTAssertEqual(stored.count, 1, "the same description was stored twice")
        XCTAssertEqual(stored.first?.categoryId, "cat-2", "the newer assignment did not win")
    }

    /// a sync replaces the categories, the assignments have to stay usable
    func testAssignmentsSurviveACategorySync() async {
        await cache.save(importAssignment: FinanceImportAssignment(
            provider: "sber",
            matchKey: "перевод в gazprombank",
            categoryId: "cat-1",
            categoryName: "Transfers"
        ))
        await cache.replaceCategories([FinanceCategory(id: "cat-1", name: "Transfers")])
        await cache.replaceCategories([])

        let stored = await cache.loadImportAssignments()
        XCTAssertEqual(stored.count, 1, "the sync dropped the remembered categories")
    }
}

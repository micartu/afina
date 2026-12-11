//
//  FinanceCache.swift
//  Caching
//
//  CoreData backed repository for the finance domain.
//  Everything the app shows comes from here, so the app stays fully
//  operational without the API service.
//

import CoreData
import Foundation

/// The API facing view of a cached transaction.
/// Local sync flags are handled by the repository itself.
public struct RemoteTransaction: Codable, Sendable {
    public let id: String
    public var accountId: String
    public var categoryId: String?
    public var actorUserId: String?
    public var amount: Double
    public var date: Date
    public var description: String
    public var type: TransactionKind
    public var targetAccountId: String?

    public init(
        id: String,
        accountId: String,
        categoryId: String? = nil,
        actorUserId: String? = nil,
        amount: Double,
        date: Date,
        description: String,
        type: TransactionKind,
        targetAccountId: String? = nil
    ) {
        self.id = id
        self.accountId = accountId
        self.categoryId = categoryId
        self.actorUserId = actorUserId
        self.amount = amount
        self.date = date
        self.description = description
        self.type = type
        self.targetAccountId = targetAccountId
    }

    public init(_ transaction: FinanceTransaction) {
        self.init(
            id: transaction.id,
            accountId: transaction.accountId,
            categoryId: transaction.categoryId,
            actorUserId: transaction.actorUserId,
            amount: transaction.amount,
            date: transaction.date,
            description: transaction.details,
            type: transaction.kind,
            targetAccountId: transaction.targetAccountId
        )
    }

    public var asLocal: FinanceTransaction {
        FinanceTransaction(
            id: id,
            accountId: accountId,
            categoryId: categoryId,
            actorUserId: actorUserId,
            amount: amount,
            date: date,
            details: description,
            kind: type,
            targetAccountId: targetAccountId,
            isDirty: false
        )
    }
}

/// Things waiting to be pushed to the API service.
public struct PendingChanges: Sendable {
    public var createdOrUpdated: [FinanceTransaction]
    public var deleted: [FinanceTransaction]

    public init(createdOrUpdated: [FinanceTransaction] = [], deleted: [FinanceTransaction] = []) {
        self.createdOrUpdated = createdOrUpdated
        self.deleted = deleted
    }

    public var isEmpty: Bool {
        createdOrUpdated.isEmpty && deleted.isEmpty
    }

    public var count: Int {
        createdOrUpdated.count + deleted.count
    }
}

/// Aggregate numbers shown by the statistics screen.
public struct CacheStatistics: Sendable, Equatable {
    public var totalTransactions: Int = 0
    public var incomeTransactions: Int = 0
    public var totalIncome: Double = 0
    public var expenseTransactions: Int = 0
    public var totalExpense: Double = 0
    public var transferTransactions: Int = 0
    public var totalNetSum: Double = 0
    public var accounts: Int = 0
    public var pending: Int = 0
    public var firstDate: Date?
    public var lastDate: Date?

    public static let empty = CacheStatistics()

    public init() {}
}

public protocol FinanceCache: AnyObject, Sendable {
    func loadAccounts() async -> [FinanceAccount]
    func loadTransactions() async -> [FinanceTransaction]
    func loadTransactions(accountId: String) async -> [FinanceTransaction]

    func replaceAccounts(_ accounts: [FinanceAccount]) async

    // family members a transaction can be attributed to
    func loadUsers() async -> [FinanceUser]
    func replaceUsers(_ users: [FinanceUser]) async
    func save(user: FinanceUser) async

    /// categories the API service assigns to a transaction; read-only locally
    func loadCategories() async -> [FinanceCategory]
    func replaceCategories(_ categories: [FinanceCategory]) async
    /// stores a single category without touching the others
    func save(category: FinanceCategory) async

    /// Categories the user picked for imported statement rows.
    /// They live in their own table so an import of one bank never touches
    /// the categories or the records the app syncs with the API service.
    func loadImportAssignments() async -> [FinanceImportAssignment]
    func loadImportAssignments(provider: String) async -> [FinanceImportAssignment]
    /// stores (or replaces) the assignment with the same id
    func save(importAssignment: FinanceImportAssignment) async
    func deleteAccount(id: String) async
    /// Removes every cached record, for the settings tab's "delete local data".
    /// The records on the API service are untouched, so the next sync brings
    /// them back.
    func deleteAll() async
    /// stores a single account without touching the others
    func save(account: FinanceAccount) async

    /// saves the record locally and marks it as dirty
    func save(_ transaction: FinanceTransaction) async
    /// saves several records at once: an import writes a whole statement
    func save(transactions: [FinanceTransaction]) async
    /// hides the record from the UI and marks the deletion as pending
    func delete(id: String) async

    /// local changes which still have to reach the API service
    func pendingChanges() async -> PendingChanges

    /// the record was pushed to the cloud
    func markSynced(id: String) async
    /// the local deletion was confirmed by the cloud
    func purge(id: String) async

    /// Replaces (or inserts) remote records. Records edited locally stay untouched
    /// until they are pushed, so that a sync never loses offline work.
    func merge(remote: [FinanceTransaction]) async
    /// Drops records which are gone on the server and were never touched locally.
    func removeMissing(remoteIDs: Set<String>) async

    func statistics() async -> CacheStatistics
}

// MARK: - CoreData implementation

public final class CoreDataFinanceCache: FinanceCache, @unchecked Sendable {
    private let storage: Storage
    private let queue = DispatchQueue(
        label: "com.bearmoni.afina.caching",
        qos: .userInitiated
    )

    public init(storage: Storage) {
        self.storage = storage
    }

    public convenience init() {
        self.init(storage: Module.initializeFinance())
    }

    // MARK: reads

    public func loadAccounts() async -> [FinanceAccount] {
        await perform { ctx in
            let entities: [CAccountEntity]? = try? ctx.directFetch(
                predicate: nil,
                sortDescriptors: [.init(key: "name")]
            )
            return (entities ?? []).compactMap { FinanceAccount(entity: $0) }
        }
    }

    public func loadTransactions() async -> [FinanceTransaction] {
        await transactions(predicate: nil)
    }

    public func loadTransactions(accountId: String) async -> [FinanceTransaction] {
        await transactions(predicate: NSPredicate(format: "accountId == %@", accountId))
    }

    public func loadUsers() async -> [FinanceUser] {
        await perform { ctx in
            let entities: [CUserMemberEntity]? = try? ctx.directFetch(
                predicate: nil,
                sortDescriptors: [.init(key: "displayName")]
            )
            return (entities ?? []).compactMap { FinanceUser(entity: $0) }
        }
    }

    public func loadCategories() async -> [FinanceCategory] {
        await perform { ctx in
            let entities: [CCategoryEntity]? = try? ctx.directFetch(
                predicate: nil,
                sortDescriptors: [.init(key: "name")]
            )
            return (entities ?? []).compactMap { FinanceCategory(entity: $0) }
        }
    }

    public func loadImportAssignments() async -> [FinanceImportAssignment] {
        await importAssignments(predicate: nil)
    }

    public func loadImportAssignments(provider: String) async -> [FinanceImportAssignment] {
        await importAssignments(predicate: NSPredicate(format: "provider == %@", provider))
    }

    // MARK: writes

    public func replaceCategories(_ categories: [FinanceCategory]) async {
        await perform { ctx in
            let existing: [CCategoryEntity]? = try? ctx.directFetch(predicate: nil, sortDescriptors: nil)
            let byId = Self.index(existing ?? [], by: \.id)
            var touched = [CCategoryEntity]()
            for category in categories {
                if let entity = byId[category.id] {
                    category.fill(entity)
                    touched.append(entity)
                } else if let entity: CCategoryEntity = try? ctx.create() {
                    category.fill(entity)
                    touched.append(entity)
                }
            }
            if !touched.isEmpty {
                try? ctx.addOrUpdate(touched)
            }
        }
    }

    public func save(category: FinanceCategory) async {
        await perform { ctx in
            if let entity = Self.first(CCategoryEntity.self, id: category.id, in: ctx) {
                category.fill(entity)
                try? ctx.addOrUpdate(entity)
            } else if let entity: CCategoryEntity = try? ctx.create() {
                category.fill(entity)
                try? ctx.addOrUpdate(entity)
            }
        }
    }

    public func save(importAssignment: FinanceImportAssignment) async {
        await perform { ctx in
            if let entity = Self.first(CImportAssignmentEntity.self, id: importAssignment.id, in: ctx) {
                importAssignment.fill(entity)
                try? ctx.addOrUpdate(entity)
            } else if let entity: CImportAssignmentEntity = try? ctx.create() {
                importAssignment.fill(entity)
                try? ctx.addOrUpdate(entity)
            }
        }
    }

    public func replaceUsers(_ users: [FinanceUser]) async {
        await perform { ctx in
            let existing: [CUserMemberEntity]? = try? ctx.directFetch(predicate: nil, sortDescriptors: nil)
            let byId = Self.index(existing ?? [], by: \.id)
            var touched = [CUserMemberEntity]()
            for user in users {
                if let entity = byId[user.id] {
                    user.fill(entity)
                    touched.append(entity)
                } else if let entity: CUserMemberEntity = try? ctx.create() {
                    user.fill(entity)
                    touched.append(entity)
                }
            }
            if !touched.isEmpty {
                try? ctx.addOrUpdate(touched)
            }
        }
    }

    public func save(user: FinanceUser) async {
        await perform { ctx in
            if let entity = Self.first(CUserMemberEntity.self, id: user.id, in: ctx) {
                user.fill(entity)
                try? ctx.addOrUpdate(entity)
            } else if let entity: CUserMemberEntity = try? ctx.create() {
                user.fill(entity)
                try? ctx.addOrUpdate(entity)
            }
        }
    }

    public func replaceAccounts(_ accounts: [FinanceAccount]) async {
        await perform { ctx in
            let existing: [CAccountEntity]? = try? ctx.directFetch(predicate: nil, sortDescriptors: nil)
            let byId = Self.index(existing ?? [], by: \.id)
            var touched = [CAccountEntity]()
            for account in accounts {
                if let entity = byId[account.id] {
                    account.fill(entity)
                    touched.append(entity)
                } else if let entity: CAccountEntity = try? ctx.create() {
                    account.fill(entity)
                    touched.append(entity)
                }
            }
            if !touched.isEmpty {
                try? ctx.addOrUpdate(touched)
            }
        }
    }

    public func save(account: FinanceAccount) async {
        await perform { ctx in
            if let entity = Self.first(CAccountEntity.self, id: account.id, in: ctx) {
                account.fill(entity)
                try? ctx.addOrUpdate(entity)
            } else if let entity: CAccountEntity = try? ctx.create() {
                account.fill(entity)
                try? ctx.addOrUpdate(entity)
            }
        }
    }

    public func deleteAccount(id: String) async {
        await perform { ctx in
            if let entities = Self.directFetch(CAccountEntity.self, "id == %@", id, in: ctx) {
                try? ctx.delete(entities)
            }
            if let entities = Self.directFetch(CTransactionEntity.self, "accountId == %@", id, in: ctx) {
                try? ctx.delete(entities)
            }
        }
    }

    public func deleteAll() async {
        await perform { ctx in
            // children before parents: transactions point at accounts, accounts at families
            try? ctx.deleteAll(CTransactionEntity.self)
            try? ctx.deleteAll(CAccountEntity.self)
            try? ctx.deleteAll(CCategoryEntity.self)
            try? ctx.deleteAll(CUserMemberEntity.self)
            try? ctx.deleteAll(CImportAssignmentEntity.self)
            try? ctx.deleteAll(CJSONEntity.self)
            try? ctx.deleteAll(CUserEntity.self)
        }
    }

    public func save(_ transaction: FinanceTransaction) async {
        await perform { ctx in
            let existing = Self.first(CTransactionEntity.self, id: transaction.id, in: ctx)
            let entity = existing ?? (try? ctx.create())
            guard let entity else { return }
            transaction.fill(entity)
            try? ctx.addOrUpdate(entity)
        }
    }

    public func save(transactions: [FinanceTransaction]) async {
        await perform { ctx in
            for transaction in transactions {
                let existing = Self.first(CTransactionEntity.self, id: transaction.id, in: ctx)
                guard let entity = existing ?? (try? ctx.create()) else { continue }
                transaction.fill(entity)
                try? ctx.addOrUpdate(entity)
            }
        }
    }

    public func delete(id: String) async {
        await perform { ctx in
            guard let entity = Self.first(CTransactionEntity.self, id: id, in: ctx) else { return }
            if entity.isDirty, !entity.isServerKnown {
                // the record never left the device, nothing to sync
                try? ctx.delete([entity])
                return
            }
            entity.isDeletedLocally = true
            entity.isDirty = true
            try? ctx.addOrUpdate(entity)
        }
    }

    public func pendingChanges() async -> PendingChanges {
        await perform { ctx in
            let entities: [CTransactionEntity]? = try? ctx.directFetch(
                predicate: NSPredicate(format: "isDirty == YES"),
                sortDescriptors: [.init(key: "dateKey")]
            )
            let pending = (entities ?? []).compactMap { FinanceTransaction(entity: $0) }
            return PendingChanges(
                createdOrUpdated: pending.filter { !$0.isPendingDeletion },
                deleted: pending.filter(\.isPendingDeletion)
            )
        }
    }

    public func markSynced(id: String) async {
        await perform { ctx in
            guard let entity = Self.first(CTransactionEntity.self, id: id, in: ctx) else { return }
            entity.isDirty = false
            entity.isDeletedLocally = false
            entity.isServerKnown = true
            try? ctx.addOrUpdate(entity)
        }
    }

    public func purge(id: String) async {
        await perform { ctx in
            guard let entity = Self.first(CTransactionEntity.self, id: id, in: ctx) else { return }
            try? ctx.delete([entity])
        }
    }

    public func merge(remote: [FinanceTransaction]) async {
        guard !remote.isEmpty else { return }
        await perform { ctx in
            let ids = remote.map(\.id)
            let existing: [CTransactionEntity]? = try? ctx.directFetch(
                predicate: NSPredicate(format: "id IN %@", ids),
                sortDescriptors: nil
            )
            let byId = Self.index(existing ?? [], by: \.id)
            var touched = [CTransactionEntity]()
            for item in remote {
                if let entity = byId[item.id] {
                    // local edits win until they are pushed
                    guard !entity.isDirty else { continue }
                    item.fill(entity)
                    entity.isDirty = false
                    entity.isDeletedLocally = false
                    entity.isServerKnown = true
                    touched.append(entity)
                } else if let entity: CTransactionEntity = try? ctx.create() {
                    item.fill(entity)
                    entity.isDirty = false
                    entity.isDeletedLocally = false
                    entity.isServerKnown = true
                    touched.append(entity)
                }
            }
            if !touched.isEmpty {
                try? ctx.addOrUpdate(touched)
            }
        }
    }

    public func removeMissing(remoteIDs: Set<String>) async {
        await perform { ctx in
            let entities: [CTransactionEntity]? = try? ctx.directFetch(
                predicate: NSPredicate(format: "isDirty == NO"),
                sortDescriptors: nil
            )
            let stale = (entities ?? []).filter { entity in
                guard let id = entity.id else { return false }
                return !remoteIDs.contains(id)
            }
            if !stale.isEmpty {
                try? ctx.delete(stale)
            }
        }
    }

    public func statistics() async -> CacheStatistics {
        await perform { ctx in
            let entities: [CTransactionEntity]? = try? ctx.directFetch(
                predicate: NSPredicate(format: "isDeletedLocally == NO"),
                sortDescriptors: nil
            )
            let transactions = (entities ?? []).compactMap { FinanceTransaction(entity: $0) }
            let accounts: [CAccountEntity]? = try? ctx.directFetch(predicate: nil, sortDescriptors: nil)
            let dates = transactions.map(\.date)

            var result = CacheStatistics()
            result.totalTransactions = transactions.count
            result.incomeTransactions = transactions.filter { $0.kind == .income }.count
            result.totalIncome = transactions
                .filter {
                    $0.kind == .income
                }.reduce(0) { $0 + $1.amount }
            result.expenseTransactions = transactions.filter { $0.kind == .expense }.count
            result.totalExpense = transactions
                .filter {
                    $0.kind == .expense
                }.reduce(0) { $0 + $1.amount }
            result.transferTransactions = transactions.filter { $0.kind == .transfer }.count
            result.accounts = accounts?.count ?? 0
            result.firstDate = dates.min()
            result.lastDate = dates.max()
            result.pending = transactions.filter(\.isDirty).count
            result.totalNetSum = transactions
                .reduce(0) { $0 + $1.amount }
            return result
        }
    }
}

// MARK: - private helpers

private extension CoreDataFinanceCache {
    func importAssignments(predicate: NSPredicate?) async -> [FinanceImportAssignment] {
        await perform { ctx in
            let entities: [CImportAssignmentEntity]? = try? ctx.directFetch(
                predicate: predicate,
                sortDescriptors: [.init(key: "updatedAt", ascending: false)]
            )
            return (entities ?? []).compactMap { FinanceImportAssignment(entity: $0) }
        }
    }

    func transactions(predicate: NSPredicate?) async -> [FinanceTransaction] {
        let filter: NSPredicate = if let predicate {
            NSCompoundPredicate(andPredicateWithSubpredicates: [
                NSPredicate(format: "isDeletedLocally == NO"),
                predicate
            ])
        } else {
            NSPredicate(format: "isDeletedLocally == NO")
        }
        let records = await perform { ctx -> [FinanceTransaction] in
            let entities: [CTransactionEntity]? = try? ctx.directFetch(
                predicate: filter,
                sortDescriptors: [
                    .init(key: "dateKey", ascending: false),
                    .init(key: "id")
                ]
            )
            return (entities ?? []).compactMap { FinanceTransaction(entity: $0) }
        }
        // `dateKey` keeps only the day, so the operations of one day come back in
        // whatever order CoreData happens to return them. Every screen lists the
        // newest operation first, down to the second, so the order is settled here.
        return records.sorted {
            $0.date > $1.date || ($0.date == $1.date && $0.id < $1.id)
        }
    }

    /// Runs the body on the storage's own background context and continues on
    /// the caller's executor once CoreData is done with the objects.
    func perform<T: Sendable>(_ body: @escaping (StorageContext) -> T) async -> T {
        await withCheckedContinuation { continuation in
            // `Storage` is not Sendable, but every access goes through `queue`,
            // which is serial: the object is never used from two places at once.
            nonisolated(unsafe) let storage = self.storage
            let queue = self.queue
            queue.async {
                storage.performBackgroundTask(syncWithMainContext: true) { ctx in
                    guard let ctx else {
                        continuation.resume(returning: body(UnavailableStorageContext()))
                        return
                    }
                    let value = body(ctx)
                    continuation.resume(returning: value)
                }
            }
        }
    }

    static func index<T>(_ values: [T], by key: KeyPath<T, String?>) -> [String: T] {
        var result = [String: T]()
        for value in values {
            if let id = value[keyPath: key] {
                result[id] = value
            }
        }
        return result
    }

    static func first<T: StorageEntityType>(
        _ type: T.Type,
        id: String?,
        in ctx: StorageContext
    ) -> T? {
        guard let id else { return nil }
        let fetched: [T]? = try? ctx.directFetch(
            predicate: NSPredicate(format: "id == %@", id),
            sortDescriptors: nil
        )
        return fetched?.first
    }

    static func directFetch<T: StorageEntityType>(
        _ type: T.Type,
        _ format: String,
        _ arg: String,
        in ctx: StorageContext
    ) -> [T]? {
        let fetched: [T]? = try? ctx.directFetch(
            predicate: NSPredicate(format: format, arg),
            sortDescriptors: nil
        )
        return fetched.flatMap { $0.isEmpty ? nil : $0 }
    }
}

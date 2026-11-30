//
//  SyncService.swift
//  Caching
//
//  Pushes the local changes to the API service and pulls remote records back.
//  It is only used when the user explicitly asks for a sync (Settings tab),
//  the rest of the app works purely from the cache.
//

import Foundation

/// What the sync engine needs from the network layer.
public protocol FinanceRemoteService: AnyObject, Sendable {
    func fetchAccounts() async throws -> [FinanceAccount]
    func fetchUsers() async throws -> [FinanceUser]
    func fetchCategories() async throws -> [FinanceCategory]
    func fetchTransactions() async throws -> [FinanceTransaction]
    func create(_ transaction: FinanceTransaction) async throws -> FinanceTransaction
    func update(_ transaction: FinanceTransaction) async throws -> FinanceTransaction
    func deleteTransaction(id: String) async throws
}

public struct SyncResult: Sendable, Equatable {
    public var uploaded: Int = 0
    public var created: Int = 0
    public var removed: Int = 0
    public var downloaded: Int = 0
    public var accounts: Int = 0

    public var summary: String {
        if uploaded + created + removed + downloaded == 0 {
            return "Everything is up to date."
        }
        var parts = [String]()
        if uploaded > 0 { parts.append("\(uploaded) uploaded") }
        if created > 0 { parts.append("\(created) new") }
        if removed > 0 { parts.append("\(removed) removed") }
        if downloaded > 0 { parts.append("\(downloaded) downloaded") }
        return parts.joined(separator: ", ") + "."
    }

    public init() {}
}

public enum SyncError: LocalizedError, Sendable {
    case offline
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .offline:
            return "The API service is not reachable."
        case let .failed(message):
            return message
        }
    }
}

/// tiny lock wrapper, keeps the async function free of raw NSLock calls
private final class SyncState: @unchecked Sendable {
    private let lock = NSLock()
    private var running = false

    func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if running { return false }
        running = true
        return true
    }

    func end() {
        lock.lock()
        running = false
        lock.unlock()
    }
}

public final class SyncService: @unchecked Sendable {
    private let cache: FinanceCache
    private let remote: FinanceRemoteService
    private let state = SyncState()

    public init(cache: FinanceCache, remote: FinanceRemoteService) {
        self.cache = cache
        self.remote = remote
    }

    /// Uploads local work first, then downloads the server state.
    public func sync() async throws -> SyncResult {
        guard state.begin() else {
            throw SyncError.failed("A sync is already running.")
        }
        defer { state.end() }

        var result = SyncResult()

        // 1. push local deletions
        let pending = await cache.pendingChanges()
        for deleted in pending.deleted {
            try await remote.deleteTransaction(id: deleted.id)
            await cache.purge(id: deleted.id)
            result.removed += 1
        }

        // 2. push local creates and updates
        for item in pending.createdOrUpdated {
            // a record the cloud has never seen has to be created: updating it
            // would ask for an id the server does not know yet
            let synced = item.isServerKnown
                ? try await remote.update(item)
                : try await remote.create(item)
            await cache.merge(remote: [synced])
            // the server may assign its own id, so the local copy is dropped
            if synced.id != item.id {
                await cache.purge(id: item.id)
            }
            await cache.markSynced(id: synced.id)
            result.uploaded += 1
        }

        // 3. pull accounts (they are created on the server side only)
        // family members are read-only here: a new one is added from the editor
        let users = try await remote.fetchUsers()
        await cache.replaceUsers(users)

        // categories are read-only: the app only shows them
        let categories = try await remote.fetchCategories()
        await cache.replaceCategories(categories)

        let accounts = try await remote.fetchAccounts()
        await cache.replaceAccounts(accounts)
        result.accounts = accounts.count

        // 4. pull transactions
        let remoteTransactions = try await remote.fetchTransactions()
        await cache.merge(remote: remoteTransactions)
        await cache.removeMissing(remoteIDs: Set(remoteTransactions.map(\.id)))
        result.downloaded = remoteTransactions.count

        return result
    }
}

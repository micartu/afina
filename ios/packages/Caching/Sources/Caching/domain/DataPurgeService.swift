//
//  DataPurgeService.swift
//  Caching
//
//  The two "delete my data" choices of the settings tab:
//  clear the local cache (the next sync brings everything back) or wipe the
//  records on the API service as well.
//

import Foundation

/// The one call the purge needs from the network layer.
public protocol FinanceRemoteWiper: AnyObject, Sendable {
    /// Removes every record the signed-in user owns on the API service.
    func deleteAllData() async throws
}

public enum DataPurgeScope: Sendable, Equatable {
    /// Only this device forgets the records; the API service keeps them.
    case localCache
    /// The records are removed on the API service first: when that fails the
    /// local copy stays, so a failed wipe never leaves the app empty.
    case everything
}

public final class DataPurgeService: @unchecked Sendable {
    private let cache: FinanceCache
    private let remote: FinanceRemoteWiper

    public init(cache: FinanceCache, remote: FinanceRemoteWiper) {
        self.cache = cache
        self.remote = remote
    }

    public func purge(_ scope: DataPurgeScope) async throws {
        switch scope {
        case .localCache:
            await cache.deleteAll()
        case .everything:
            // server first: if it fails the cache still has the records
            try await remote.deleteAllData()
            await cache.deleteAll()
        }
    }
}

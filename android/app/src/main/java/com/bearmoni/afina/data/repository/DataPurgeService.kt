package com.bearmoni.afina.data.repository

/**
 * Port of `Caching/DataPurgeService.swift`.
 *
 * Two different deletions live behind the settings button:
 *
 * - [DataPurgeScope.LOCAL_CACHE] only drops what is on the device, the next sync
 *   brings everything back from the API service;
 * - [DataPurgeScope.EVERYTHING] deletes the records on the server as well, which
 *   cannot be undone.
 */
enum class DataPurgeScope {
    LOCAL_CACHE,
    EVERYTHING,
}

/** What the purge needs from the cloud; kept apart from the sync engine. */
interface FinanceRemoteWiper {
    suspend fun deleteAllData()
}

/**
 * Deletes the records of the signed in user.
 *
 * The server goes first on purpose: a refused or failed request must leave the
 * device with its records, never the other way around.
 */
class DataPurgeService(
    private val cache: FinanceCache,
    private val remote: FinanceRemoteWiper,
) {
    suspend fun purge(scope: DataPurgeScope) {
        if (scope == DataPurgeScope.EVERYTHING) {
            remote.deleteAllData()
        }
        cache.deleteAll()
    }
}
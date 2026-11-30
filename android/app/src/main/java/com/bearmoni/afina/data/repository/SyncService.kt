package com.bearmoni.afina.data.repository


data class SyncResult(
    var uploaded: Int = 0,
    var created: Int = 0,
    var removed: Int = 0,
    var downloaded: Int = 0,
    var accounts: Int = 0
) {
    val summary: String
        get() {
            if (uploaded + created + removed + downloaded == 0) return "Everything is up to date."
            val parts = buildList {
                if (uploaded > 0) add("$uploaded uploaded")
                if (created > 0) add("$created new")
                if (removed > 0) add("$removed removed")
                if (downloaded > 0) add("$downloaded downloaded")
            }
            return parts.joinToString(", ") + "."
        }
}

sealed class SyncError(message: String) : Exception(message) {
    class Offline : SyncError("The API service is not reachable.")
    class Failed(val detail: String) : SyncError(detail)
    class AlreadyRunning : SyncError("A sync is already running.")
}

/**
 * Pushes the local changes to the API service and pulls remote records back.
 * It is only used when the user explicitly asks for a sync (Settings tab),
 * the rest of the app works purely from the cache.
 *
 * Port of `Caching/SyncService.swift`.
 */
class SyncService(
    private val cache: FinanceCache,
    private val remote: FinanceRemoteService
) {
    private val lock = Any()
    private var running = false

    /** Uploads local work first, then downloads the server state. */
    suspend fun sync(): SyncResult {
        if (!begin()) throw SyncError.AlreadyRunning()
        try {
            val result = SyncResult()

            // 1. push local deletions
            val pending = cache.pendingChanges()
            for (deleted in pending.deleted) {
                remote.deleteTransaction(deleted)
                cache.purge(deleted.id)
                result.removed += 1
            }

            // 2. push local creates and updates
            for (item in pending.createdOrUpdated) {
                // a record the cloud has never seen has to be created: updating it
                // would ask for an id the server does not know yet
                val synced = if (item.isServerKnown) {
                    remote.update(item)
                } else {
                    remote.create(item)
                }
                // the answer of the server is the new state of the record
                cache.merge(listOf(synced.copy(isDirty = false, isPendingDeletion = false, isServerKnown = true)))
                // the server may assign its own id, so the local copy is dropped
                if (synced.id != item.id) {
                    cache.purge(item.id)
                }
                cache.markSynced(synced.id)
                result.uploaded += 1
            }

            // 3. pull accounts (they are created on the server side only)
            // family members are read-only here: a new one is added from the editor
            val users = remote.fetchUsers()
            cache.replaceUsers(users)

            // categories are read-only: the app only groups the operations by them
            val categories = remote.fetchCategories()
            cache.replaceCategories(categories)

            val accounts = remote.fetchAccounts()
            cache.replaceAccounts(accounts)
            result.accounts = accounts.size

            // 4. pull transactions
            val remoteTransactions = remote.fetchTransactions()
            cache.merge(remoteTransactions)
            cache.removeMissing(remoteTransactions.map { it.id }.toSet())

            result.downloaded = remoteTransactions.size

            return result
        } finally {
            end()
        }
    }

    private fun begin(): Boolean {
        synchronized(lock) {
            if (running) return false
            running = true
            return true
        }
    }

    private fun end() {
        synchronized(lock) { running = false }
    }
}

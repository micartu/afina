package com.bearmoni.afina.data.repository

import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.local.FinanceDao
import com.bearmoni.afina.data.local.toEntity
import com.bearmoni.afina.data.local.toModel
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceImportAssignment
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.roundToLong

/** Things waiting to be pushed to the API service. */
data class PendingChanges(
    val createdOrUpdated: List<FinanceTransaction> = emptyList(),
    val deleted: List<FinanceTransaction> = emptyList(),
) {
    val isEmpty: Boolean get() = createdOrUpdated.isEmpty() && deleted.isEmpty()
    val count: Int get() = createdOrUpdated.size + deleted.size
}

/** Aggregate numbers shown by the statistics screen. */
data class CacheStatistics(
    val totalTransactions: Int = 0,
    val incomeTransactions: Int = 0,
    val expenseTransactions: Int = 0,
    val transferTransactions: Int = 0,
    val totalIncome: String = "",
    val totalExpense: String = "",
    val totalNetSum: String = "",
    val accounts: Int = 0,
    val pending: Int = 0,
    val firstDate: java.time.Instant? = null,
    val lastDate: java.time.Instant? = null,
)

/**
 * Repository over the local database, mirrors
 * `Caching/Sources/Caching/domain/FinanceCache.swift`.
 *
 * The protocol had to stay an interface in Swift (Core Data implementation);
 * in Kotlin the Room DAO already is an abstraction, so the repository is a
 * single class which is easy to drive from tests with an in-memory database.
 */
class FinanceCache(
    private val dao: FinanceDao,
) {
    // reads ------------------------------------------------------------------

    suspend fun loadAccounts(): List<FinanceAccount> = dao.accounts().map { it.toModel() }

    suspend fun loadTransactions(): List<FinanceTransaction> = dao.transactions().map { it.toModel() }

    suspend fun loadTransactions(accountId: String): List<FinanceTransaction> = dao.transactionsForAccount(accountId).map { it.toModel() }

    /** family members a transaction can be attributed to */
    suspend fun loadUsers(): List<FinanceUser> = dao.members().map { it.toModel() }

    /** categories the API service assigns to a transaction; read-only locally */
    suspend fun loadCategories(): List<FinanceCategory> = dao.categories().map { it.toModel() }

    suspend fun accountCount(): Int = dao.accountCount()

    /**
     * the categories the user assigned to imported operations, of every bank:
     * the resolver filters by provider itself
     */
    suspend fun loadImportAssignments(): List<FinanceImportAssignment> = dao.importAssignments().map { it.toModel() }

    suspend fun loadImportAssignments(provider: ImportProvider): List<FinanceImportAssignment> =
        dao.importAssignments(provider.rawValue).map { it.toModel() }

    // writes -----------------------------------------------------------------

    suspend fun replaceAccounts(accounts: List<FinanceAccount>) {
        if (accounts.isEmpty()) return
        dao.upsertAccounts(accounts.map { it.toEntity() })
    }

    suspend fun replaceUsers(users: List<FinanceUser>) {
        if (users.isEmpty()) return
        dao.upsertMembers(users.map { it.toEntity() })
    }

    suspend fun replaceCategories(categories: List<FinanceCategory>) {
        if (categories.isEmpty()) return
        dao.upsertCategories(categories.map { it.toEntity() })
    }

    suspend fun save(user: FinanceUser) {
        dao.upsertMembers(listOf(user.toEntity()))
    }

    /** stores a single account without touching the others */
    suspend fun save(account: FinanceAccount) {
        dao.upsertAccounts(listOf(account.toEntity()))
    }

    /**
     * stores a single category without touching the others
     *
     * Used by the import: the bucket of a bank has to exist before the imported
     * transactions can point at it.
     */
    suspend fun save(category: FinanceCategory) {
        dao.upsertCategories(listOf(category.toEntity()))
    }

    suspend fun deleteAccount(id: String) {
        dao.deleteAccountWithTransactions(id)
    }

    /** remembers the category of imported operations, one row per assignment */
    suspend fun save(importAssignments: List<FinanceImportAssignment>) {
        if (importAssignments.isEmpty()) return
        dao.upsertImportAssignments(importAssignments.map { it.toEntity() })
    }

    /** saves the record locally and marks it as dirty */
    suspend fun save(transaction: FinanceTransaction) {
        dao.upsertTransaction(transaction.toEntity())
    }

    /** hides the record from the UI and marks the deletion as pending */
    suspend fun delete(id: String) {
        val entity = dao.transaction(id) ?: return
        if (entity.isDirty && !entity.isServerKnown) {
            // the record never left the device, nothing to sync
            dao.deleteTransaction(id)
            return
        }
        dao.updateTransaction(
            entity.copy(isDeletedLocally = true, isDirty = true),
        )
    }

    // sync bookkeeping -------------------------------------------------------

    /**
     * Drops every cached record. Port of `FinanceCache.deleteAll` (iOS).
     *
     * Nothing is pushed here: a local wipe only forgets what the device holds,
     * the next sync brings the records of the signed in user back.
     */
    suspend fun deleteAll() {
        dao.clearAll()
    }

    /** local changes which still have to reach the API service */
    suspend fun pendingChanges(): PendingChanges {
        val pending = dao.pending().map { it.toModel() }
        return PendingChanges(
            createdOrUpdated = pending.filter { !it.isPendingDeletion },
            deleted = pending.filter { it.isPendingDeletion },
        )
    }

    /** the record was pushed to the cloud */
    suspend fun markSynced(id: String) {
        val entity = dao.transaction(id) ?: return
        dao.updateTransaction(
            entity.copy(isDirty = false, isDeletedLocally = false, isServerKnown = true),
        )
    }

    /** the local deletion was confirmed by the cloud */
    suspend fun purge(id: String) {
        dao.deleteTransaction(id)
    }

    /**
     * Replaces (or inserts) remote records. Records edited locally stay untouched
     * until they are pushed, so that a sync never loses offline work.
     */
    suspend fun merge(remote: List<FinanceTransaction>) {
        if (remote.isEmpty()) return
        val existing = dao.transactionsByIds(remote.map { it.id }).associateBy { it.id }
        val touched =
            remote.mapNotNull { item ->
                val entity = existing[item.id]
                // a copy that already carries the server state is not a local edit
                if (entity != null && entity.isDirty && item.isDirty) return@mapNotNull null
                item.toEntity().copy(isDirty = false, isDeletedLocally = false, isServerKnown = true)
            }
        if (touched.isNotEmpty()) {
            dao.upsertTransactions(touched)
        }
    }

    /** Drops records which are gone on the server and were never touched locally. */
    suspend fun removeMissing(remoteIds: Set<String>) {
        val stale =
            dao
                .syncedTransactions()
                .filter { !it.isDirty && it.id !in remoteIds }
                .map { it.id }
        if (stale.isNotEmpty()) {
            dao.deleteTransactions(stale)
        }
    }

    suspend fun statistics(): CacheStatistics {
        val transactions = dao.visibleTransactions().map { it.toModel() }
        val dates = transactions.map { it.date }
        return CacheStatistics(
            totalTransactions = transactions.size,
            incomeTransactions = transactions.count { it.kind == TransactionKind.INCOME },
            expenseTransactions = transactions.count { it.kind == TransactionKind.EXPENSE },
            transferTransactions = transactions.count { it.kind == TransactionKind.TRANSFER },
            totalIncome = format(transactions.filter { it.kind == TransactionKind.INCOME }.sumOf { it.amount }),
            totalExpense = format(transactions.filter { it.kind == TransactionKind.EXPENSE }.sumOf { it.amount }),
            totalNetSum = format(transactions.sumOf { it.amount }),
            accounts = dao.accountCount(),
            pending = transactions.count { it.isDirty },
            firstDate = dates.minOrNull(),
            lastDate = dates.maxOrNull(),
        )
    }

    fun format(
        value: Double,
        locale: Locale = Locale.getDefault(),
    ): String {
        val formatter =
            NumberFormat.getNumberInstance(locale).apply {
                maximumFractionDigits = 2
                minimumFractionDigits = if (value == value.roundToLong().toDouble()) 0 else 2
            }
        return formatter.format(value)
    }
}
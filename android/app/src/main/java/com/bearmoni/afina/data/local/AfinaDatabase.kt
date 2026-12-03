package com.bearmoni.afina.data.local

import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.RoomDatabase
import androidx.room.Transaction
import androidx.room.Update

/**
 * Room entities: the Android counterpart of `CachingModel.xcdatamodeld`.
 * Everything the app shows comes from here, so the app stays fully operational
 * without the API service.
 */
@Entity(tableName = "accounts")
data class AccountEntity(
    @PrimaryKey val id: String,
    val familyId: String,
    val name: String,
    val type: String,
    val currency: String,
    val initialBalance: Double,
)

@Entity(tableName = "members")
data class UserEntity(
    @PrimaryKey val id: String,
    val familyId: String,
    val email: String,
    val displayName: String,
)

@Entity(tableName = "categories")
data class CategoryEntity(
    @PrimaryKey val id: String,
    val name: String,
    val hexColor: String,
    val type: String,
)

@Entity(tableName = "transactions")
data class TransactionEntity(
    @PrimaryKey val id: String,
    val accountId: String,
    val categoryId: String?,
    val actorUserId: String?,
    val amount: Double,
    /** epoch millis: keeps the range queries sortable */
    val date: Long,
    val details: String,
    val type: String,
    val targetAccountId: String?,
    val isDirty: Boolean,
    val isDeletedLocally: Boolean,
    val isServerKnown: Boolean,
)

/**
 * A category the user assigned to the operations of an imported statement.
 *
 * Port of `CImportAssignmentEntity` / `FinanceImportAssignment`: it keeps the
 * provider of the file the row came from (`sber`), the normalized operation
 * description the row was matched by and the category the user picked for it.
 *
 * The row is deliberately bank agnostic: a parser for another bank gets the
 * remembered categories for free, it only has to hand over the description of
 * every operation.
 */
@Entity(tableName = "import_assignments")
data class ImportAssignmentEntity(
    /** `provider|normalized description`, see `ImportMatchKey` */
    @PrimaryKey val id: String,
    val provider: String,
    val matchKey: String,
    val categoryId: String,
    /** the name at the time of the assignment: the row still shows something when the category is gone */
    val categoryName: String,
    /** epoch millis */
    val updatedAt: Long,
)

@Dao
interface FinanceDao {
    // reads ------------------------------------------------------------------

    @Query("SELECT * FROM accounts ORDER BY name COLLATE NOCASE")
    suspend fun accounts(): List<AccountEntity>

    @Query("SELECT * FROM accounts WHERE id = :id LIMIT 1")
    suspend fun account(id: String): AccountEntity?

    @Query("SELECT * FROM members ORDER BY displayName COLLATE NOCASE")
    suspend fun members(): List<UserEntity>

    @Query("SELECT * FROM categories ORDER BY name COLLATE NOCASE")
    suspend fun categories(): List<CategoryEntity>

    @Query("SELECT * FROM transactions WHERE isDeletedLocally = 0 ORDER BY date DESC, id ASC")
    suspend fun transactions(): List<TransactionEntity>

    @Query("SELECT * FROM transactions WHERE isDeletedLocally = 0 AND accountId = :accountId ORDER BY date DESC, id ASC")
    suspend fun transactionsForAccount(accountId: String): List<TransactionEntity>

    @Query("SELECT * FROM transactions WHERE id = :id LIMIT 1")
    suspend fun transaction(id: String): TransactionEntity?

    @Query("SELECT * FROM transactions WHERE isDirty = 1 ORDER BY date ASC")
    suspend fun pending(): List<TransactionEntity>

    @Query("SELECT * FROM transactions WHERE isDeletedLocally = 0")
    suspend fun visibleTransactions(): List<TransactionEntity>

    @Query("SELECT * FROM transactions WHERE id IN (:ids)")
    suspend fun transactionsByIds(ids: List<String>): List<TransactionEntity>

    @Query("SELECT * FROM import_assignments ORDER BY matchKey COLLATE NOCASE")
    suspend fun importAssignments(): List<ImportAssignmentEntity>

    @Query("SELECT * FROM import_assignments WHERE provider = :provider ORDER BY matchKey COLLATE NOCASE")
    suspend fun importAssignments(provider: String): List<ImportAssignmentEntity>

    @Query("SELECT * FROM transactions WHERE isDeletedLocally = 0")
    suspend fun syncedTransactions(): List<TransactionEntity>

    @Query("SELECT COUNT(*) FROM accounts")
    suspend fun accountCount(): Int

    // writes -----------------------------------------------------------------

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAccounts(accounts: List<AccountEntity>)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertMembers(members: List<UserEntity>)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertCategories(categories: List<CategoryEntity>)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertTransaction(transaction: TransactionEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertTransactions(transactions: List<TransactionEntity>)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertImportAssignments(assignments: List<ImportAssignmentEntity>)

    @Update
    suspend fun updateTransaction(transaction: TransactionEntity)

    @Query("DELETE FROM transactions WHERE id = :id")
    suspend fun deleteTransaction(id: String)

    @Query("DELETE FROM accounts WHERE id = :id")
    suspend fun deleteAccount(id: String)

    @Query("DELETE FROM transactions WHERE accountId = :accountId")
    suspend fun deleteAccountTransactions(accountId: String)

    @Query("DELETE FROM transactions WHERE id IN (:ids)")
    suspend fun deleteTransactions(ids: List<String>)

    @Transaction
    suspend fun deleteAccountWithTransactions(id: String) {
        deleteAccount(id)
        deleteAccountTransactions(id)
    }

    // wiping everything ------------------------------------------------------

    @Query("DELETE FROM transactions")
    suspend fun clearTransactions()

    @Query("DELETE FROM accounts")
    suspend fun clearAccounts()

    @Query("DELETE FROM categories")
    suspend fun clearCategories()

    @Query("DELETE FROM members")
    suspend fun clearMembers()

    @Query("DELETE FROM import_assignments")
    suspend fun clearImportAssignments()

    /**
     * Drops every cached record. Children go first, parents last, so no reader
     * ever sees a transaction whose account is already gone.
     */
    @Transaction
    suspend fun clearAll() {
        clearTransactions()
        clearImportAssignments()
        clearAccounts()
        clearCategories()
        clearMembers()
    }
}

@Database(
    entities = [
        AccountEntity::class,
        UserEntity::class,
        CategoryEntity::class,
        TransactionEntity::class,
        ImportAssignmentEntity::class,
    ],
    version = 3,
    exportSchema = true,
)
abstract class AfinaDatabase : RoomDatabase() {
    abstract fun financeDao(): FinanceDao
}
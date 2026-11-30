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
    val initialBalance: Double
)

@Entity(tableName = "members")
data class UserEntity(
    @PrimaryKey val id: String,
    val familyId: String,
    val email: String,
    val displayName: String
)

@Entity(tableName = "categories")
data class CategoryEntity(
    @PrimaryKey val id: String,
    val name: String,
    val hexColor: String,
    val type: String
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
    val isServerKnown: Boolean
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
}

@Database(
    entities = [
        AccountEntity::class,
        UserEntity::class,
        CategoryEntity::class,
        TransactionEntity::class
    ],
    version = 2,
    exportSchema = true
)
abstract class AfinaDatabase : RoomDatabase() {
    abstract fun financeDao(): FinanceDao
}

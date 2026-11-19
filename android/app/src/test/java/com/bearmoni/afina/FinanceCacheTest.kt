package com.bearmoni.afina

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.bearmoni.afina.data.local.AfinaDatabase
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.time.Instant

/** Mirrors the CacheTests of the iOS `Caching` package. */
@RunWith(RobolectricTestRunner::class)
class FinanceCacheTest {

    private lateinit var database: AfinaDatabase
    private lateinit var cache: FinanceCache

    private val account = FinanceAccount(
        id = "acc-1",
        familyId = "fam-1",
        name = "Main",
        kind = AccountKind.CHECKING,
        currency = "EUR",
        initialBalance = 100.0
    )

    @Before
    fun setUp() {
        database = Room.inMemoryDatabaseBuilder(
            ApplicationProvider.getApplicationContext(),
            AfinaDatabase::class.java
        ).allowMainThreadQueries().build()
        cache = FinanceCache(database.financeDao())
    }

    @After
    fun tearDown() = database.close()

    private fun transaction(
        id: String = FinanceTransaction.newId(),
        amount: Double = -10.0,
        kind: TransactionKind = TransactionKind.EXPENSE,
        details: String = "Coffee"
    ) = FinanceTransaction(
        id = id,
        accountId = account.id,
        amount = amount,
        date = Instant.parse("2026-11-16T10:00:00Z"),
        details = details,
        kind = kind
    )

    @Test
    fun savesAndReadsAccounts() = runTest {
        cache.save(account)
        val loaded = cache.loadAccounts()
        assertEquals(1, loaded.size)
        assertEquals(AccountKind.CHECKING, loaded.first().kind)
        assertEquals(100.0, loaded.first().initialBalance, 0.001)
    }

    @Test
    fun savesTransactionAsPending() = runTest {
        cache.save(account)
        val item = transaction()
        cache.save(item)

        val loaded = cache.loadTransactions()
        assertEquals(1, loaded.size)
        assertTrue(loaded.first().isDirty)
        assertFalse(loaded.first().isServerKnown)

        val pending = cache.pendingChanges()
        assertEquals(1, pending.createdOrUpdated.size)
        assertEquals(0, pending.deleted.size)
    }

    @Test
    fun deletingAnUnsyncedRecordRemovesItCompletely() = runTest {
        cache.save(account)
        val item = transaction()
        cache.save(item)
        cache.delete(item.id)

        assertTrue(cache.loadTransactions().isEmpty())
        assertTrue(cache.pendingChanges().isEmpty)
    }

    @Test
    fun deletingASyncedRecordQueuesTheDeletion() = runTest {
        cache.save(account)
        val item = transaction()
        cache.save(item)
        cache.markSynced(item.id)

        cache.delete(item.id)

        assertTrue(cache.loadTransactions().isEmpty())
        val pending = cache.pendingChanges()
        assertEquals(1, pending.deleted.size)
        assertEquals(item.id, pending.deleted.first().id)
    }

    @Test
    fun mergeKeepsLocalEditsUntilTheyArePushed() = runTest {
        cache.save(account)
        val local = transaction(details = "Edited offline")
        cache.save(local)

        cache.merge(listOf(transaction(id = local.id, details = "Server copy")))
        assertEquals("Edited offline", cache.loadTransactions().first().details)

        cache.markSynced(local.id)
        cache.merge(listOf(transaction(id = local.id, details = "Server copy")))
        assertEquals("Server copy", cache.loadTransactions().first().details)
    }

    @Test
    fun removeMissingDropsOnlySyncedRecords() = runTest {
        cache.save(account)
        val synced = transaction(details = "gone")
        cache.save(synced)
        cache.markSynced(synced.id)
        val local = transaction(details = "local")
        cache.save(local)

        cache.removeMissing(emptySet())

        val remaining = cache.loadTransactions()
        assertEquals(1, remaining.size)
        assertEquals("local", remaining.first().details)
    }

    @Test
    fun deletingAnAccountRemovesItsTransactions() = runTest {
        cache.save(account)
        cache.save(transaction())
        cache.deleteAccount(account.id)

        assertTrue(cache.loadAccounts().isEmpty())
        assertTrue(cache.loadTransactions().isEmpty())
        assertNull(cache.loadAccounts().firstOrNull())
    }

    @Test
    fun statisticsCountKindsAndPendingRecords() = runTest {
        cache.save(account)
        cache.save(transaction(amount = 100.0, kind = TransactionKind.INCOME))
        cache.save(transaction())
        cache.save(transaction())

        val stats = cache.statistics()
        assertEquals(3, stats.totalTransactions)
        assertEquals(1, stats.incomeTransactions)
        assertEquals(2, stats.expenseTransactions)
        assertEquals(3, stats.pending)
        assertEquals(1, stats.accounts)
    }
}

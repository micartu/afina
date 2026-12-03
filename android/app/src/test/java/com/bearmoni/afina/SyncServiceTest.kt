package com.bearmoni.afina

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.bearmoni.afina.data.local.AfinaDatabase
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.FinanceRemoteService
import com.bearmoni.afina.data.repository.SyncService
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.time.Instant

/** A remote which records calls, the `MockRemote` of the Swift tests. */
private class FakeRemote : FinanceRemoteService {
    val created = mutableListOf<FinanceTransaction>()
    val updated = mutableListOf<FinanceTransaction>()
    val deleted = mutableListOf<String>()
    var remoteTransactions: List<FinanceTransaction> = emptyList()

    /** what the server keeps: pushed records end up here */
    val serverTransactions = mutableListOf<FinanceTransaction>()
    var accounts: List<FinanceAccount> =
        listOf(
            FinanceAccount("acc-1", "fam-1", "Main", AccountKind.SAVINGS, "EUR", 10.0),
        )
    var users: List<FinanceUser> = listOf(FinanceUser("u-1", "fam-1", "a@b.c", "Anna"))
    var categories: List<FinanceCategory> = emptyList()

    override suspend fun fetchAccounts() = accounts

    override suspend fun fetchUsers() = users

    override suspend fun fetchCategories(): List<FinanceCategory> = categories

    override suspend fun fetchTransactions() = remoteTransactions + serverTransactions

    override suspend fun create(transaction: FinanceTransaction): FinanceTransaction {
        created += transaction
        val stored =
            transaction.copy(
                id = if (transaction.id.startsWith("client-")) "server-${created.size}" else transaction.id,
                isDirty = false,
                isServerKnown = true,
            )
        serverTransactions += stored
        return transaction.copy(
            id = if (transaction.id.startsWith("client-")) "server-${created.size}" else transaction.id,
            isDirty = false,
            isServerKnown = true,
        )
    }

    override suspend fun update(transaction: FinanceTransaction): FinanceTransaction {
        updated += transaction
        // the server answers with the stored record, exactly like the API service
        serverTransactions.removeAll { it.id == transaction.id }
        serverTransactions += transaction.copy(isDirty = false, isServerKnown = true)
        return transaction.copy(isDirty = false, isServerKnown = true)
    }

    override suspend fun deleteTransaction(transaction: FinanceTransaction) {
        deleted += transaction.id
        serverTransactions.removeAll { it.id == transaction.id }
    }

    override suspend fun createMember(displayName: String) =
        FinanceUser("new-$displayName", "fam-1", "$displayName@local.afina", displayName)

    override suspend fun createAccount(account: FinanceAccount) = account

    override suspend fun updateAccount(account: FinanceAccount) = account

    override suspend fun deleteAccount(accountId: String) = Unit

    override suspend fun deleteAllData() = Unit
}

@RunWith(RobolectricTestRunner::class)
class SyncServiceTest {
    private lateinit var database: AfinaDatabase
    private lateinit var cache: FinanceCache
    private lateinit var remote: FakeRemote
    private lateinit var sync: SyncService

    private fun transaction(
        id: String = FinanceTransaction.newId(),
        details: String = "Coffee",
        serverKnown: Boolean = false,
    ) = FinanceTransaction(
        id = id,
        accountId = "acc-1",
        amount = -10.0,
        date = Instant.parse("2026-11-16T10:00:00Z"),
        details = details,
        kind = TransactionKind.EXPENSE,
        isServerKnown = serverKnown,
    )

    @Before
    fun setUp() {
        database =
            Room
                .inMemoryDatabaseBuilder(
                    ApplicationProvider.getApplicationContext(),
                    AfinaDatabase::class.java,
                ).allowMainThreadQueries()
                .build()
        cache = FinanceCache(database.financeDao())
        remote = FakeRemote()
        sync = SyncService(cache, remote)
    }

    @After
    fun tearDown() = database.close()

    @Test
    fun pushesNewRecordsWithCreate() =
        runTest {
            val local = transaction(id = "client-1")
            cache.save(local)

            val result = sync.sync()

            assertEquals(1, result.uploaded)
            assertEquals(1, remote.created.size)
            assertTrue(remote.updated.isEmpty())
            // the server assigned its own id, the local copy is gone
            val stored = cache.loadTransactions()
            assertEquals(1, stored.size)
            assertEquals("server-1", stored.first().id)
            assertFalse(stored.first().isDirty)
            assertTrue(stored.first().isServerKnown)
        }

    @Test
    fun pushesKnownRecordsWithUpdate() =
        runTest {
            val local = transaction(serverKnown = true)
            cache.save(local)

            sync.sync()

            assertEquals(1, remote.updated.size)
            assertTrue(remote.created.isEmpty())
            assertFalse(cache.loadTransactions().first().isDirty)
        }

    @Test
    fun pushesQueuedDeletions() =
        runTest {
            val local = transaction(serverKnown = true)
            cache.save(local)
            cache.markSynced(local.id)
            cache.delete(local.id)

            val result = sync.sync()

            assertEquals(1, result.removed)
            assertEquals(listOf(local.id), remote.deleted)
            assertTrue(cache.loadTransactions().isEmpty())
        }

    @Test
    fun pullsAccountsUsersAndTransactions() =
        runTest {
            remote.remoteTransactions = listOf(transaction(id = "srv-9", details = "From server"))

            val result = sync.sync()

            assertEquals(1, result.accounts)
            assertEquals(1, cache.loadAccounts().size)
            assertEquals(AccountKind.SAVINGS, cache.loadAccounts().first().kind)
            assertEquals(1, cache.loadUsers().size)
            assertEquals("From server", cache.loadTransactions().first().details)
        }

    @Test
    fun dropsRecordsTheServerNoLongerHas() =
        runTest {
            val stale = transaction(details = "stale")
            cache.save(stale)
            cache.markSynced(stale.id)

            remote.remoteTransactions = emptyList()
            sync.sync()

            assertTrue(cache.loadTransactions().isEmpty())
        }
}
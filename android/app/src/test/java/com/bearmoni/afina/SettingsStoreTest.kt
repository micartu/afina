package com.bearmoni.afina

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.auth.AuthTokenStore
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.remote.ApiServiceConfiguration
import com.bearmoni.afina.data.remote.AuthToken
import com.bearmoni.afina.data.remote.HttpTransport
import com.bearmoni.afina.data.remote.LoggedInUser
import com.bearmoni.afina.data.repository.FinanceRemoteService
import com.bearmoni.afina.data.repository.SyncService
import com.bearmoni.afina.ui.common.Strings
import com.bearmoni.afina.ui.settings.SettingsAction
import com.bearmoni.afina.ui.settings.SettingsEffect
import com.bearmoni.afina.ui.settings.SettingsState
import com.bearmoni.afina.ui.settings.SettingsStore
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.time.Instant

/**
 * The signed in user and the sign-out button moved from the Statistics tab to
 * the Settings tab. The store is where the move can be checked without a UI: it
 * reads the session for the name and turns the confirmed sign-out into
 * [SettingsEffect.Logout].
 */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class SettingsStoreTest {
    private val prefs by lazy {
        ApplicationProvider
            .getApplicationContext<Context>()
            .getSharedPreferences("afina.settings.test.${System.nanoTime()}", Context.MODE_PRIVATE)
    }

    // the tab only reports what the cache holds
    private val statistics = emptyList<FinanceTransaction>()
    private val cache by lazy {
        // the import reads the accounts through the cache, so the query has to
        // run inline: a `runTest` does not wait for Room's own executor
        val executor =
            java.util.concurrent.Executor { command -> command.run() }
        com.bearmoni.afina.data.repository.FinanceCache(
            androidx.room.Room
                .inMemoryDatabaseBuilder(
                    ApplicationProvider.getApplicationContext(),
                    com.bearmoni.afina.data.local.AfinaDatabase::class.java,
                ).allowMainThreadQueries()
                .setQueryExecutor(executor)
                .setTransactionExecutor(executor)
                .build()
                .financeDao(),
        )
    }

    // MARK: - the account card

    @Test
    fun `the store shows the signed in user`() =
        runTest {
            val store = makeStore(user = LoggedInUser("dmitry", "d@example.com", "Dmitry"))

            assertEquals("the account card has no name to show", "Dmitry", store.state.value.user)
        }

    @Test
    fun `the store prefers the login when the session has no name`() =
        runTest {
            val store = makeStore(user = LoggedInUser("dmitry", null, null))

            assertEquals("the account card would be empty", "dmitry", store.state.value.user)
        }

    @Test
    fun `without a session there is no user row`() =
        runTest {
            assertNull("the account card would show an empty name", makeStore().state.value.user)
        }

    // MARK: - the sign-out

    @Test
    fun `sign out asks for confirmation first`() =
        runTest {
            val store = makeStore(user = LoggedInUser("dmitry", null, null), scope = this)
            val effects = mutableListOf<SettingsEffect>()
            // the effects have no replay, so they are collected before they are sent
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(SettingsAction.LogoutTapped)

            assertEquals("the sign-out is not confirmed", 1, effects.size)
            val alert = effects.single() as SettingsEffect.ShowAlert
            assertEquals(SettingsEffect.AlertKind.SIGN_OUT, alert.kind)
            assertTrue("the session was dropped without a confirmation", effects.none { it is SettingsEffect.Logout })
        }

    @Test
    fun `the confirmed sign out leaves the tab`() =
        runTest {
            val store = makeStore(user = LoggedInUser("dmitry", null, null), scope = this)
            val effects = mutableListOf<SettingsEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(SettingsAction.LogoutTapped)
            store.send(SettingsAction.LogoutConfirmed)

            assertEquals("the confirmed sign-out never left the settings tab", 1, effects.count { it is SettingsEffect.Logout })
        }

    // MARK: - the import

    @Test
    fun `the import opens the picker and waits for a file`() =
        runTest {
            val store = makeStore(scope = this)

            store.send(SettingsAction.ImportTapped)

            assertTrue("the file picker was never asked for", store.state.value.isPickingImportFile)
            assertTrue("a pick is already running", !store.state.value.canImport)
        }

    @Test
    fun `a cancelled pick leaves the import section as it was`() =
        runTest {
            val store = makeStore(scope = this)

            store.send(SettingsAction.ImportTapped)
            store.send(SettingsAction.ImportCancelled)

            assertTrue("the picker stayed open", !store.state.value.isPickingImportFile)
            assertTrue("the import is stuck", store.state.value.canImport)
        }

    @Test
    fun `a statement without an account is refused`() =
        runTest {
            val store = makeStore(scope = this)
            val effects = mutableListOf<SettingsEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            // the cache of the test is empty, so a statement with rows has nowhere to go
            store.send(SettingsAction.ImportFilePicked(READABLE_STATEMENT))
            advanceUntilIdle()

            val alert = effects.filterIsInstance<SettingsEffect.ShowAlert>().single()
            assertEquals("the failure was reported as a broken file", "The statement could not be read", alert.title)
            assertEquals(
                "the user is told to add an account",
                "Add an account before importing a statement.",
                alert.message,
            )
            assertTrue("the review screen opened without an account", effects.none { it is SettingsEffect.OpenImportReview })
            assertTrue("the import stayed busy", !store.state.value.isReadingImportFile)
        }

    @Test
    fun `an unreadable file is reported instead of opening the review`() =
        runTest {
            val store = makeStore(scope = this)
            val effects = mutableListOf<SettingsEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(SettingsAction.ImportFilePicked("/no/such/receipt.txt"))
            advanceUntilIdle()

            val alert = effects.filterIsInstance<SettingsEffect.ShowAlert>().single()
            assertEquals("The statement could not be read", alert.title)
            assertEquals(
                "The file is not a statement this app can read.",
                alert.message,
            )
            assertTrue("a broken file reached the review screen", effects.none { it is SettingsEffect.OpenImportReview })
        }

    @Test
    fun `another bank is picked in the import section`() =
        runTest {
            val store = makeStore(scope = this)

            store.send(
                SettingsAction.ImportProviderChanged(
                    com.bearmoni.afina.data.importing.ImportProvider.SBER,
                ),
            )

            assertEquals(
                com.bearmoni.afina.data.importing.ImportProvider.SBER,
                store.state.value.importProvider,
            )
        }

    // MARK: - deleting data

    @Test
    fun `deleting data asks what has to go`() =
        runTest {
            seedAccount()
            val remote = RemoteSpy()
            val store = makeStore(scope = this, remote = remote)
            val effects = mutableListOf<SettingsEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(SettingsAction.DeleteDataTapped)

            // nothing is deleted before the user picked one of the two options
            val alert = effects.single() as SettingsEffect.ShowAlert
            assertEquals(SettingsEffect.AlertKind.DELETE_DATA, alert.kind)
            assertEquals("the server was wiped without a confirmation", 0, remote.calls)
            assertEquals(
                "the cache was emptied without a confirmation",
                1,
                cache.loadAccounts().size,
            )
        }

    @Test
    fun `the local choice forgets the cache but keeps the server`() =
        runTest {
            seedAccount()
            val remote = RemoteSpy()
            val store = makeStore(scope = this, remote = remote)

            store.send(SettingsAction.DeleteDataTapped)
            store.send(SettingsAction.DeleteLocalConfirmed)
            advanceUntilIdle()

            assertEquals("the local cache still holds the records", 0, cache.loadAccounts().size)
            assertEquals("the cloud copy was deleted by the local-only choice", 0, remote.calls)
            assertTrue("the deletion stayed busy", !store.state.value.isDeletingData)
        }

    @Test
    fun `the cloud choice asks again before it deletes anything`() =
        runTest {
            seedAccount()
            val remote = RemoteSpy()
            val store = makeStore(scope = this, remote = remote)
            val effects = mutableListOf<SettingsEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(SettingsAction.DeleteEverythingConfirmed)
            advanceUntilIdle()

            // a second, explicit confirmation: this one cannot be undone
            val alert = effects.filterIsInstance<SettingsEffect.ShowAlert>().single()
            assertEquals(SettingsEffect.AlertKind.DELETE_EVERYTHING, alert.kind)
            assertEquals("the server was wiped before the second confirmation", 0, remote.calls)
        }

    @Test
    fun `the confirmed cloud choice deletes everything`() =
        runTest {
            seedAccount()
            val remote = RemoteSpy()
            val store = makeStore(scope = this, remote = remote)

            store.send(SettingsAction.DeleteEverythingConfirmed)
            store.send(SettingsAction.DeleteEverythingFinalConfirmed)
            advanceUntilIdle()

            assertEquals("the server still holds the records", 1, remote.calls)
            assertEquals("the local cache still holds the records", 0, cache.loadAccounts().size)
        }

    @Test
    fun `when the server refuses the records stay on the device`() =
        runTest {
            seedAccount()
            val remote = RemoteSpy()
            remote.error =
                com.bearmoni.afina.data.remote.ApiFailure
                    .Http(500, "boom")
            val store = makeStore(scope = this, remote = remote)
            val effects = mutableListOf<SettingsEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(SettingsAction.DeleteEverythingFinalConfirmed)
            advanceUntilIdle()

            assertEquals("a failed wipe emptied the device anyway", 1, cache.loadAccounts().size)
            val alert = effects.filterIsInstance<SettingsEffect.ShowAlert>().single()
            assertEquals("the failure was not reported", Strings.forTests().get(R.string.settings_delete_failed), alert.title)
            assertTrue("the deletion stayed busy", !store.state.value.isDeletingData)
        }

    // MARK: - helpers

    /** one cached account, so the tests can tell an empty cache from a full one */
    private suspend fun seedAccount() {
        cache.save(
            com.bearmoni.afina.data.model.FinanceAccount(
                id = "acc-1",
                familyId = "fam-1",
                name = "Cash",
                kind = com.bearmoni.afina.data.model.AccountKind.CASH,
                currency = "USD",
                initialBalance = 100.0,
            ),
        )
    }

    /** counts the server wipes, so a test can tell "asked" from "deleted" */
    private class RemoteSpy : com.bearmoni.afina.data.repository.FinanceRemoteWiper {
        var calls = 0
        var error: Throwable? = null

        override suspend fun deleteAllData() {
            calls++
            error?.let { throw it }
        }
    }

    private fun makeStore(
        user: LoggedInUser? = null,
        scope: TestScope = TestScope(UnconfinedTestDispatcher()),
        remote: RemoteSpy = RemoteSpy(),
    ): SettingsStore =
        SettingsStore(
            sync = SyncService(cache, NoRemote),
            preferences = SyncPreferences(prefs),
            auth =
                AuthService(
                    config = ApiServiceConfiguration.local,
                    store = MemoryTokenStore(user),
                    transport = HttpTransport(),
                ),
            cache = cache,
            purge =
                com.bearmoni.afina.data.repository
                    .DataPurgeService(cache = cache, remote = remote),
            strings = Strings.forTests(),
            openFile = { uri -> java.io.File(uri) },
            // the fake parser recognises exactly one file name, so a test can pick
            // either a statement it can read or a file it cannot
            parseStatement = { _, file ->
                if (file.name == READABLE_STATEMENT) {
                    SYNTHETIC
                } else {
                    throw com.bearmoni.afina.data.model.StatementImportError
                        .UnreadableFile()
                }
            },
            // the screens reduce on the main thread; a test scope has to reduce on
            // its own dispatcher or `runTest` would wait for a never-run looper
            reduceDispatcher = kotlinx.coroutines.test.UnconfinedTestDispatcher(scope.testScheduler),
            scope = scope,
        )

    private companion object {
        /** the file name the fake parser reads; every other name is unreadable */
        const val READABLE_STATEMENT = "statement.pdf"

        /** a statement with one operation; the parse step of the test returns it */
        val SYNTHETIC =
            com.bearmoni.afina.data.model.ParsedStatement(
                providerId = "sber",
                rows =
                    listOf(
                        com.bearmoni.afina.data.model.ParsedStatementRow(
                            id = "row-1",
                            date = Instant.parse("2026-11-17T15:23:00Z"),
                            description = "Перевод СБП",
                            bankCategory = "Переводы",
                            amount = -500.0,
                            balance = 1_000.0,
                        ),
                    ),
                accountLabel = "Сбер 0000",
                declaredIncome = 1_000.0,
                declaredExpense = 1_000.0,
            )
    }

    /** no token and no user: the tab shows no account card */
    private class MemoryTokenStore(
        user: LoggedInUser?,
    ) : AuthTokenStore {
        override var token: AuthToken? =
            user?.let {
                AuthToken("test", null, "Bearer", Instant.now().plusSeconds(3600))
            }
        override var user: LoggedInUser? = user

        override fun clear() {
            token = null
            user = null
        }
    }

    /** the tests never sync, the remote only has to exist */
    private object NoRemote : FinanceRemoteService {
        override suspend fun fetchAccounts(): List<FinanceAccount> = emptyList()

        override suspend fun fetchUsers() = emptyList<com.bearmoni.afina.data.model.FinanceUser>()

        override suspend fun fetchCategories() = emptyList<com.bearmoni.afina.data.model.FinanceCategory>()

        override suspend fun fetchTransactions() = emptyList<FinanceTransaction>()

        override suspend fun create(transaction: FinanceTransaction) = transaction

        override suspend fun update(transaction: FinanceTransaction) = transaction

        override suspend fun deleteTransaction(transaction: FinanceTransaction) = Unit

        override suspend fun createMember(displayName: String) = throw UnsupportedOperationException()

        override suspend fun createAccount(account: FinanceAccount) = account

        override suspend fun updateAccount(account: FinanceAccount) = account

        override suspend fun deleteAccount(accountId: String) = Unit

        override suspend fun deleteAllData() = Unit
    }
}
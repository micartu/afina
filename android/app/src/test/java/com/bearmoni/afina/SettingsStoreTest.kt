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
        ApplicationProvider.getApplicationContext<Context>()
            .getSharedPreferences("afina.settings.test.${System.nanoTime()}", Context.MODE_PRIVATE)
    }

    // the tab only reports what the cache holds
    private val statistics = emptyList<FinanceTransaction>()
    private val cache by lazy {
        com.bearmoni.afina.data.repository.FinanceCache(
            androidx.room.Room.inMemoryDatabaseBuilder(
                ApplicationProvider.getApplicationContext(),
                com.bearmoni.afina.data.local.AfinaDatabase::class.java
            ).allowMainThreadQueries().build().financeDao()
        )
    }

    // MARK: - the account card

    @Test
    fun `the store shows the signed in user`() = runTest {
        val store = makeStore(user = LoggedInUser("dmitry", "d@example.com", "Dmitry"))

        assertEquals("the account card has no name to show", "Dmitry", store.state.value.user)
    }

    @Test
    fun `the store prefers the login when the session has no name`() = runTest {
        val store = makeStore(user = LoggedInUser("dmitry", null, null))

        assertEquals("the account card would be empty", "dmitry", store.state.value.user)
    }

    @Test
    fun `without a session there is no user row`() = runTest {
        assertNull("the account card would show an empty name", makeStore().state.value.user)
    }

    // MARK: - the sign-out

    @Test
    fun `sign out asks for confirmation first`() = runTest {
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
    fun `the confirmed sign out leaves the tab`() = runTest {
        val store = makeStore(user = LoggedInUser("dmitry", null, null), scope = this)
        val effects = mutableListOf<SettingsEffect>()
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
            store.effects.toList(effects)
        }

        store.send(SettingsAction.LogoutTapped)
        store.send(SettingsAction.LogoutConfirmed)

        assertEquals("the confirmed sign-out never left the settings tab", 1, effects.count { it is SettingsEffect.Logout })
    }

    // MARK: - helpers

    private fun makeStore(
        user: LoggedInUser? = null,
        scope: TestScope = TestScope(UnconfinedTestDispatcher())
    ): SettingsStore = SettingsStore(
        sync = SyncService(cache, NoRemote),
        preferences = SyncPreferences(prefs),
        auth = AuthService(
            config = ApiServiceConfiguration.local,
            store = MemoryTokenStore(user),
            transport = HttpTransport()
        ),
        strings = Strings.forTests(),
        scope = scope
    )

    /** no token and no user: the tab shows no account card */
    private class MemoryTokenStore(user: LoggedInUser?) : AuthTokenStore {
        override var token: AuthToken? = user?.let {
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
    }
}
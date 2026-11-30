package com.bearmoni.afina.di

import com.bearmoni.afina.BuildConfig
import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncService
import java.time.Instant
import java.time.temporal.ChronoUnit
import kotlin.random.Random

/**
 * Fills the local cache with demo accounts and operations so the UI can be
 * checked without a running API service and Keycloak.
 *
 * Enabled with `adb shell am start -n com.bearmoni.Afina.debug/... --ez afina-demo-data true`
 * or the `-afina-demo-data` launch extra -- the same flag names the iOS target uses.
 */
object DebugSeeder {

    private val args: List<String> by lazy { LaunchArgs.arguments() }

    val isEnabled: Boolean get() = args.contains("-afina-demo-data")
    val isSelfTest: Boolean get() = args.contains("-afina-selftest")
    val isSyncProbe: Boolean get() = BuildConfig.DEBUG && args.contains("-afina-syncprobe")

    suspend fun seedIfNeeded(cache: FinanceCache) {
        if (!isEnabled && !isSelfTest) return
        val existing = cache.loadTransactions()
        if (existing.isNotEmpty()) return

        val accounts = listOf(
            FinanceAccount("acc-main", "fam-1", "Main account", AccountKind.CHECKING, "EUR", 1250.0),
            FinanceAccount("acc-cash", "fam-1", "Cash", AccountKind.CASH, "EUR", 120.0),
            FinanceAccount("acc-savings", "fam-1", "Savings", AccountKind.SAVINGS, "EUR", 4800.0)
        )
        cache.replaceAccounts(accounts)

        // family members, so the "Who paid" picker has content without a sync
        cache.replaceUsers(
            listOf(
                FinanceUser("user-michael", "fam-1", "michael@example.com", "Michael"),
                FinanceUser("user-anna", "fam-1", "anna@example.com", "Anna"),
                FinanceUser("user-kid", "fam-1", "kid@example.com", "Max")
            )
        )

        // categories, so the reports group the operations without a sync
        cache.replaceCategories(
            listOf(
                FinanceCategory("cat-salary", "Salary", "#2e7d32", TransactionKind.INCOME),
                FinanceCategory("cat-freelance", "Freelance", "#00897b", TransactionKind.INCOME),
                FinanceCategory("cat-groceries", "Groceries", "#c62828", TransactionKind.EXPENSE),
                FinanceCategory("cat-cafe", "Café", "#6d4c41", TransactionKind.EXPENSE),
                FinanceCategory("cat-home", "Home", "#5e35b1", TransactionKind.EXPENSE),
                FinanceCategory("cat-transport", "Transport", "#1565c0", TransactionKind.EXPENSE),
                FinanceCategory("cat-health", "Health", "#ad1457", TransactionKind.EXPENSE)
            )
        )

        val samples = listOf(
            Sample(0, 2400.0, TransactionKind.INCOME, "Salary", "acc-main", "cat-salary", "user-michael"),
            Sample(1, 62.4, TransactionKind.EXPENSE, "Groceries", "acc-main", "cat-groceries", "user-anna"),
            Sample(2, 12.9, TransactionKind.EXPENSE, "Coffee", "acc-cash", "cat-cafe", "user-michael"),
            Sample(4, 130.0, TransactionKind.EXPENSE, "Utilities", "acc-main", "cat-home", "user-anna"),
            Sample(6, 300.0, TransactionKind.INCOME, "Freelance", "acc-main", "cat-freelance", "user-michael"),
            Sample(9, 45.5, TransactionKind.EXPENSE, "Fuel", "acc-cash", "cat-transport", "user-kid"),
            Sample(12, 89.0, TransactionKind.EXPENSE, "Pharmacy", "acc-main", "cat-health", "user-anna"),
            Sample(18, 15.0, TransactionKind.EXPENSE, "Parking", "acc-cash", "cat-transport", "user-michael"),
            Sample(25, 700.0, TransactionKind.INCOME, "Bonus", "acc-main", "cat-salary", "user-michael"),
            Sample(35, 210.0, TransactionKind.EXPENSE, "Clothes", "acc-main", "cat-groceries", "user-anna"),
            Sample(50, 55.0, TransactionKind.EXPENSE, "Books", "acc-cash", "cat-cafe", "user-kid"),
            Sample(70, 1200.0, TransactionKind.EXPENSE, "Rent", "acc-main", "cat-home", "user-michael")
        )

        val now = Instant.now()
        for (sample in samples) {
            val date = now.minus(sample.dayOffset.toLong(), ChronoUnit.DAYS)
            val transaction = FinanceTransaction(
                id = FinanceTransaction.newId(),
                accountId = sample.accountId,
                categoryId = sample.categoryId,
                actorUserId = sample.actorUserId,
                amount = sample.kind.signedAmount(sample.amount),
                date = date,
                details = sample.details,
                kind = sample.kind,
                isDirty = false,
                isServerKnown = true
            )
            cache.save(transaction)
            cache.markSynced(transaction.id)
        }
    }

    /** Exercises the cache without UI input, so the write path can be verified. */
    suspend fun runSelfTest(cache: FinanceCache) {
        val account = cache.loadAccounts().firstOrNull()
        if (account == null) {
            log("[selftest] FAIL no accounts")
            return
        }

        val created = FinanceTransaction(
            id = FinanceTransaction.newId(),
            accountId = account.id,
            amount = -42.5,
            date = Instant.now(),
            details = "Self test expense",
            kind = TransactionKind.EXPENSE
        )
        cache.save(created)

        cache.save(created.copy(details = "Self test expense (edited)", amount = -84.25))
        val pendingAfterSave = cache.pendingChanges()
        log("[selftest] pending after save: created=${pendingAfterSave.createdOrUpdated.size} deleted=${pendingAfterSave.deleted.size}")
        log("[selftest] loaded edited record: ${cache.loadTransactions().firstOrNull { it.id == created.id }?.details}")

        cache.delete(created.id)
        val pendingAfterDelete = cache.pendingChanges()
        val stillVisible = cache.loadTransactions().any { it.id == created.id }
        log("[selftest] after delete: pending=${pendingAfterDelete.count} stillVisible=$stillVisible")

        val synced = cache.loadTransactions().firstOrNull { !it.isDirty }
        if (synced == null) {
            log("[selftest] no synced record to delete")
        } else {
            cache.delete(synced.id)
            val queued = cache.pendingChanges()
            log("[selftest] synced delete: queued=${queued.deleted.size} visible=${cache.loadTransactions().any { it.id == synced.id }}")
        }

        val newAccount = FinanceAccount("acc-probe", account.familyId, "Probe USD", AccountKind.SAVINGS, "USD", 250.0)
        cache.save(newAccount)
        val stored = cache.loadAccounts().firstOrNull { it.id == "acc-probe" }
        if (stored == null) {
            log("[selftest] FAIL account not saved")
        } else {
            log("[selftest] account saved: name=${stored.name} currency=${stored.currency} kind=${stored.kind.rawValue} balance=${stored.initialBalance}")
            cache.save(stored.copy(currency = "GBP"))
            val afterEdit = cache.loadAccounts().firstOrNull { it.id == "acc-probe" }
            log("[selftest] currency changed=${afterEdit?.currency == "GBP"} count=${cache.loadAccounts().size}")
        }

        val stats = cache.statistics()
        log("[selftest] stats total=${stats.totalTransactions} pending=${stats.pending}")

        val members = cache.loadUsers()
        log("[selftest] members=${members.size} names=${members.joinToString(",") { it.displayName }}")
        val member = members.firstOrNull()
        if (member != null) {
            val attributed = FinanceTransaction(
                id = FinanceTransaction.newId(),
                accountId = account.id,
                actorUserId = member.id,
                amount = -5.0,
                date = Instant.now(),
                details = "attributed",
                kind = TransactionKind.EXPENSE
            )
            cache.save(attributed)
            val reloaded = cache.loadTransactions().firstOrNull { it.id == attributed.id }
            log("[selftest] attribution stored=${reloaded?.actorUserId == member.id}")
            cache.save(attributed.copy(actorUserId = null))
            log("[selftest] detachment cleared=${cache.loadTransactions().firstOrNull { it.id == attributed.id }?.actorUserId == null}")
        }
    }

    /** Signs in with the credentials from the launch environment and runs one real sync. */
    suspend fun runSyncProbe(auth: AuthService, sync: SyncService, cache: FinanceCache) {
        val login = System.getenv("AFINA_PROBE_LOGIN")
        val password = System.getenv("AFINA_PROBE_PASSWORD")
        if (login == null || password == null) {
            log("[probe] FAIL missing AFINA_PROBE_LOGIN / AFINA_PROBE_PASSWORD")
            return
        }
        log("[probe] signing in as $login")
        runCatching { auth.login(login, password) }
            .onFailure { log("[probe] FAIL login: ${it.message}"); return }
        log("[probe] signed in")

        val result = runCatching { sync.sync() }
        result.onFailure { log("[probe] FAIL sync: ${it.message}"); return }
        log("[probe] sync OK: ${result.getOrNull()?.summary}")

        val accounts = cache.loadAccounts()
        val transactions = cache.loadTransactions()
        log("[probe] cached accounts=${accounts.size} transactions=${transactions.size}")
        log("[probe] kinds: " + accounts.map { it.kind.title }.toSet().sorted().joinToString(","))
        transactions.firstOrNull()?.let {
            log("[probe] sample: ${it.kind.apiValue} ${it.amount} ${it.date}")
        }

        val account = accounts.firstOrNull() ?: run {
            log("[probe] FAIL no account to write to")
            return
        }
        val local = FinanceTransaction(
            id = FinanceTransaction.newId(),
            accountId = account.id,
            amount = -12.5,
            date = Instant.now(),
            details = "probe ${Random.nextInt(1000, 9999)}",
            kind = TransactionKind.EXPENSE
        )
        cache.save(local)
        log("[probe] queued a local expense ${local.amount}")
        runCatching { sync.sync() }
            .onFailure { log("[probe] FAIL push: ${it.message}"); return }
            .onSuccess { log("[probe] push OK: ${it.summary}") }

        val stored = cache.loadTransactions().firstOrNull { it.id == local.id }
        if (stored != null) {
            log("[probe] after push: id=${stored.id} dirty=${stored.isDirty} serverKnown=${stored.isServerKnown}")
            cache.delete(stored.id)
            val pending = cache.pendingChanges()
            log("[probe] queued deletions=${pending.deleted.size}")
            runCatching { sync.sync() }
                .onFailure { log("[probe] FAIL delete sync: ${it.message}") }
                .onSuccess { log("[probe] delete sync OK: ${it.summary}") }
        }
    }

    private fun log(message: String) = println(message)

    private data class Sample(
        val dayOffset: Int,
        val amount: Double,
        val kind: TransactionKind,
        val details: String,
        val accountId: String,
        val categoryId: String,
        val actorUserId: String
    )
}

/** Reads the launch extras into the `-flag` list the seeder understands. */
object LaunchArgs {
    private var cached: List<String>? = null

    fun set(arguments: List<String>) {
        cached = arguments
    }

    fun arguments(): List<String> = cached ?: emptyList()
}

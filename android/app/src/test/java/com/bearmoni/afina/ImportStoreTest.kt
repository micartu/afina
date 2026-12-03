package com.bearmoni.afina

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.bearmoni.afina.data.importing.ImportCategoryChoice
import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.local.AfinaDatabase
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.ParsedStatement
import com.bearmoni.afina.data.model.ParsedStatementRow
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.ui.importing.ImportAction
import com.bearmoni.afina.ui.importing.ImportEffect
import com.bearmoni.afina.ui.importing.ImportStore
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.time.Instant

/**
 * The review screen of an import is the point where the money enters the app, so
 * the two things that matter are: cancelling writes nothing, and confirming
 * writes exactly the rows the screen showed, with the categories the user picked.
 */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class ImportStoreTest {
    private val database by lazy {
        val executor = java.util.concurrent.Executor { command -> command.run() }
        Room
            .inMemoryDatabaseBuilder(
                ApplicationProvider.getApplicationContext(),
                AfinaDatabase::class.java,
            ).allowMainThreadQueries()
            .setQueryExecutor(executor)
            .setTransactionExecutor(executor)
            .build()
    }

    private val cache by lazy { FinanceCache(database.financeDao()) }

    private val account =
        FinanceAccount(
            id = "account-1",
            familyId = "family-1",
            name = "Сбер",
            kind = com.bearmoni.afina.data.model.AccountKind.CASH,
            currency = "RUB",
            initialBalance = 0.0,
        )

    private val groceries = FinanceCategory(id = "cat-groceries", name = "Продукты")

    private val statement =
        ParsedStatement(
            providerId = "sber",
            accountLabel = "Сбер 0000",
            declaredIncome = 100_000.0,
            declaredExpense = 1_000.0,
            rows =
                listOf(
                    ParsedStatementRow(
                        id = "row-1",
                        date = Instant.parse("2026-11-17T15:23:00Z"),
                        description = "Пятёрочка",
                        bankCategory = "Супермаркеты",
                        amount = -1_000.0,
                        balance = 99_000.0,
                    ),
                    ParsedStatementRow(
                        id = "row-2",
                        date = Instant.parse("2026-11-18T08:00:00Z"),
                        description = "Зарплата",
                        bankCategory = "Зачисления",
                        amount = 100_000.0,
                        balance = 199_000.0,
                    ),
                ),
        )

    // MARK: - the review

    @Test
    fun `the first import files every row under the bucket of the bank`() =
        runTest {
            val store = makeStore()
            store.send(ImportAction.Appeared)
            advanceUntilIdle()

            val state = store.state.value
            assertEquals("the statement is not loaded", 2, state.rows.size)
            assertEquals("the account of the statement is not shown", "Сбер 0000", state.accountName)
            assertTrue(
                "a fresh import should not claim remembered categories",
                state.rows.all { it.choice.source == ImportCategoryChoice.Source.PROVIDER_DEFAULT },
            )
            assertEquals("nothing was remembered yet", 0, state.rememberedCount)
        }

    @Test
    fun `the totals of the review are the totals of the rows`() =
        runTest {
            val store = makeStore()
            store.send(ImportAction.Appeared)
            advanceUntilIdle()

            assertEquals(100_000.0, store.state.value.totalIncome, 0.001)
            assertEquals(1_000.0, store.state.value.totalExpense, 0.001)
        }

    @Test
    fun `a remembered category is applied without asking again`() =
        runTest {
            // the earlier import filed "Пятёрочка" under food
            cache.save(groceries)
            cache.save(
                listOf(
                    com.bearmoni.afina.data.model.FinanceImportAssignment(
                        provider = "sber",
                        matchKey =
                            com.bearmoni.afina.data.model.ImportMatchKey
                                .normalize("Пятёрочка"),
                        categoryId = groceries.id,
                        categoryName = groceries.name,
                    ),
                ),
            )

            val store = makeStore()
            store.send(ImportAction.Appeared)
            advanceUntilIdle()

            val first =
                store.state.value.rows
                    .first { it.parsed.id == "row-1" }
            assertEquals("the remembered category was not applied", groceries.id, first.choice.id)
            assertEquals(1, store.state.value.rememberedCount)
        }

    // MARK: - writing

    @Test
    fun `cancelling writes nothing`() =
        runTest {
            val store = makeStore()
            val effects = mutableListOf<ImportEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(ImportAction.Appeared)
            advanceUntilIdle()
            store.send(ImportAction.CancelTapped)
            advanceUntilIdle()

            assertTrue("cancelling an import wrote transactions", cache.loadTransactions().isEmpty())
            assertTrue("cancelling an import remembered categories", cache.loadImportAssignments().isEmpty())
            assertTrue("the screen did not close", effects.contains(ImportEffect.Dismiss))
        }

    @Test
    fun `confirming writes one transaction per row`() =
        runTest {
            val store = makeStore()
            val effects = mutableListOf<ImportEffect>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                store.effects.toList(effects)
            }

            store.send(ImportAction.Appeared)
            advanceUntilIdle()
            store.send(ImportAction.ConfirmTapped)
            advanceUntilIdle()

            val written = cache.loadTransactions(account.id)
            assertEquals("the statement did not become transactions", 2, written.size)

            val spend = written.single { it.amount < 0 }
            assertEquals("the spend changed amount", -1_000.0, spend.amount, 0.001)
            assertEquals("the spend lost its description", "Пятёрочка", spend.details)
            assertEquals(TransactionKind.EXPENSE, spend.kind)
            assertEquals(
                "the spend was not filed under the bucket of the bank",
                ImportProvider.SBER.defaultCategoryId,
                spend.categoryId,
            )

            val income = written.single { it.amount > 0 }
            assertEquals("the income changed amount", 100_000.0, income.amount, 0.001)
            assertEquals(TransactionKind.INCOME, income.kind)

            assertTrue(
                "the review screen stayed open after the import",
                effects.any { it is ImportEffect.Finished && it.count == 2 },
            )
        }

    @Test
    fun `the picked category is written and remembered`() =
        runTest {
            cache.save(groceries)

            val store = makeStore()
            store.send(ImportAction.Appeared)
            advanceUntilIdle()

            val food =
                store.state.value.rows
                    .first { it.parsed.id == "row-1" }
                    .options
                    .single { it.id == groceries.id }
            store.send(ImportAction.CategoryChanged(rowId = "row-1", choice = food))
            store.send(ImportAction.ConfirmTapped)
            advanceUntilIdle()

            val spend = cache.loadTransactions(account.id).single { it.amount < 0 }
            assertEquals("the picked category was not written", groceries.id, spend.categoryId)

            // every row of the statement is remembered, so the next import files
            // the same operations by itself
            val assignment =
                cache
                    .loadImportAssignments(ImportProvider.SBER)
                    .single { it.matchKey == com.bearmoni.afina.data.model.ImportMatchKey.normalize("Пятёрочка") }
            assertEquals("the decision was not remembered", groceries.id, assignment.categoryId)
            assertEquals("the name was not kept for the next import", groceries.name, assignment.categoryName)
        }

    @Test
    fun `the bucket of the bank is created before it is used`() =
        runTest {
            val store = makeStore()
            store.send(ImportAction.Appeared)
            advanceUntilIdle()
            store.send(ImportAction.ConfirmTapped)
            advanceUntilIdle()

            val bucket =
                cache
                    .loadCategories()
                    .singleOrNull { it.id == ImportProvider.SBER.defaultCategoryId }
            assertNotNull("the transactions point at a category that does not exist", bucket)
            assertEquals("SBER", bucket?.name)
        }

    // MARK: - helpers

    private fun makeStore(scope: TestScope = TestScope(UnconfinedTestDispatcher())) =
        ImportStore(
            cache = cache,
            statement = statement,
            provider = ImportProvider.SBER,
            accountId = account.id,
            scope = scope,
            reduceDispatcher = UnconfinedTestDispatcher(scope.testScheduler),
        )

    @Test
    fun `the account of the statement is the one the rows are written to`() =
        runTest {
            val store = makeStore()
            store.send(ImportAction.Appeared)
            advanceUntilIdle()
            store.send(ImportAction.ConfirmTapped)
            advanceUntilIdle()

            assertNull(
                "a row leaked out of the statement's account",
                cache.loadTransactions().firstOrNull { it.accountId != account.id },
            )
        }
}
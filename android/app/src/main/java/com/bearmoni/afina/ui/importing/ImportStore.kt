package com.bearmoni.afina.ui.importing

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.importing.ImportCategoryResolver
import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceImportAssignment
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.ImportMatchKey
import com.bearmoni.afina.data.model.ParsedStatement
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import java.util.UUID

/**
 * The review screen of an import: one row per operation of the statement, each
 * with the category it is going to be filed under.
 *
 * Nothing is written to the cache until the user confirms, so cancelling an
 * import leaves no trace. On confirm the rows become [FinanceTransaction]s of
 * the account the statement belongs to and the picked categories are remembered
 * for the next import of the same bank.
 *
 * Port of `ImportStore.swift`.
 */
class ImportStore(
    private val cache: FinanceCache,
    private val statement: ParsedStatement,
    private val provider: ImportProvider,
    private val accountId: String,
    scope: kotlinx.coroutines.CoroutineScope,
    /**
     * Where the actions are reduced.
     *
     * The screen wants the main thread; a unit test injects its own dispatcher so
     * a suspending action can be awaited with `runTest`.
     */
    reduceDispatcher: kotlinx.coroutines.CoroutineDispatcher = kotlinx.coroutines.Dispatchers.Main.immediate,
) : MviStore<ImportState, ImportAction, ImportEffect>(
        ImportState(provider = provider, isLoading = true),
        scope,
        reduceDispatcher,
    ) {
    override suspend fun reduce(action: ImportAction) {
        when (action) {
            ImportAction.Appeared -> {
                load()
            }

            is ImportAction.CategoryChanged -> {
                val index = currentState.rows.indexOfFirst { it.id == action.rowId }
                if (index < 0) return
                setState { state ->
                    val rows = state.rows.toMutableList()
                    rows[index] = rows[index].copy(choice = action.choice, isOverridden = true)
                    state.copy(rows = rows)
                }
            }

            ImportAction.ConfirmTapped -> {
                confirm()
            }

            ImportAction.CancelTapped -> {
                emit(ImportEffect.Dismiss)
            }
        }
    }

    // loading ----------------------------------------------------------------

    private suspend fun load() =
        coroutineScope {
            val categories = async { cache.loadCategories() }
            val assignments = async { cache.loadImportAssignments(provider) }
            val storedCategories = categories.await()
            val storedAssignments = assignments.await()

            val rows =
                statement.rows.map { row ->
                    ImportRow(
                        id = row.id,
                        parsed = row,
                        choice =
                            ImportCategoryResolver.resolve(
                                row = row,
                                provider = provider,
                                categories = storedCategories,
                                assignments = storedAssignments,
                            ),
                        options =
                            ImportCategoryResolver.options(
                                row = row,
                                provider = provider,
                                categories = storedCategories,
                                assignments = storedAssignments,
                            ),
                    )
                }

            setState {
                it.copy(
                    rows = rows,
                    accountName = statement.accountLabel,
                    categories = storedCategories,
                    rememberedCount =
                        rows.count {
                            it.choice.source == com.bearmoni.afina.data.importing.ImportCategoryChoice.Source.REMEMBERED ||
                                it.choice.source == com.bearmoni.afina.data.importing.ImportCategoryChoice.Source.MATCHED_BY_NAME
                        },
                    isLoading = false,
                )
            }
        }

    // writing ----------------------------------------------------------------

    /** writes the operations of the statement and remembers the categories */
    private suspend fun confirm() {
        if (!currentState.canImport) return
        setState { it.copy(isImporting = true) }

        val rows = currentState.rows

        // a category the statement falls back to has to exist before the
        // transactions can point at it
        val fallback = ImportCategoryResolver.providerBucket(provider)
        val used = rows.mapTo(mutableSetOf()) { it.choice.id }
        val known = cache.loadCategories().map { it.id }.toMutableSet()
        if (fallback.id in used && fallback.id !in known) {
            cache.save(
                FinanceCategory(
                    id = fallback.id,
                    name = fallback.name,
                    hexColor = fallback.hexColor,
                    kind = TransactionKind.EXPENSE,
                ),
            )
            known += fallback.id
        }

        val transactions =
            rows.map { row ->
                FinanceTransaction(
                    id = UUID.randomUUID().toString(),
                    accountId = accountId,
                    categoryId = row.choice.id,
                    actorUserId = null,
                    amount = row.parsed.amount,
                    date = row.parsed.date,
                    details = row.descriptionText,
                    kind = if (row.parsed.amount >= 0) TransactionKind.INCOME else TransactionKind.EXPENSE,
                )
            }
        for (transaction in transactions) {
            cache.save(transaction)
        }

        // the decision is stored apart from the transactions, so the next import
        // of the same bank files the same operations by itself
        val assignments =
            rows.mapNotNull { row ->
                val key = ImportMatchKey.normalize(row.parsed.description)
                if (key.isEmpty()) {
                    null
                } else {
                    FinanceImportAssignment(
                        provider = provider.rawValue,
                        matchKey = key,
                        categoryId = row.choice.id,
                        categoryName = row.choice.name,
                    )
                }
            }
        cache.save(assignments)

        setState { it.copy(isImporting = false) }
        emit(ImportEffect.Finished(transactions.size))
    }
}
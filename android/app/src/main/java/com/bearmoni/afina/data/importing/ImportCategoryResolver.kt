package com.bearmoni.afina.data.importing

import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceImportAssignment
import com.bearmoni.afina.data.model.ImportMatchKey
import com.bearmoni.afina.data.model.ParsedStatementRow
import com.bearmoni.afina.data.model.TransactionKind

/**
 * The category a row is filed under and where that decision came from.
 */
data class ImportCategoryChoice(
    val id: String,
    val name: String,
    val hexColor: String,
    val source: Source,
) {
    enum class Source {
        /** picked by the user in an earlier import of the same bank */
        REMEMBERED,

        /** the name of a category matched the whole description of the row */
        MATCHED_BY_NAME,

        /** the bank's own `КАТЕГОРИЯ` bucket */
        PROVIDER_DEFAULT,

        /** the user picked it in this import */
        CHOSEN,
    }

    /** the "КАТЕГОРИЯ" marker the review screen shows next to a bank bucket */
    val isProviderBucket: Boolean get() = source == Source.PROVIDER_DEFAULT
}

/**
 * Which category an imported operation ends up in.
 *
 * The rules, in the order they apply to a row:
 *
 *  1. what the user decided the last time a row with the same
 *     "Описание операции" was imported ([FinanceImportAssignment]),
 *  2. a category the user named after the whole description of the row,
 *  3. otherwise the statement's own bucket, the category of the provider
 *     marked as `КАТЕГОРИЯ`.
 *
 * Only the description is matched, exactly and as a whole, because that is the
 * only field every bank statement carries and the only one a user can retype.
 *
 * Port of `ImportCategoryResolver.swift`.
 */
object ImportCategoryResolver {
    /** the choice for [row] out of the assignments of earlier imports and the categories of the cache */
    fun resolve(
        row: ParsedStatementRow,
        provider: ImportProvider,
        categories: List<FinanceCategory>,
        assignments: List<FinanceImportAssignment>,
    ): ImportCategoryChoice {
        val key = ImportMatchKey.normalize(row.description)

        // 1. what the user decided before
        //    (an assignment of another bank describes another statement and is
        //    never applied, even when the store hands every assignment over)
        val remembered =
            assignments.firstOrNull {
                it.provider == provider.rawValue && it.matchKey == key
            }
        if (remembered != null) {
            val category = categories.firstOrNull { it.id == remembered.categoryId }
            if (category != null) {
                return choice(category, ImportCategoryChoice.Source.REMEMBERED)
            }
        }

        // 2. a category the user named exactly like the operation
        //    (`Перевод в Gazprombank. Операция по счету ****4508`)
        if (key.isNotEmpty()) {
            val category =
                categories.firstOrNull {
                    ImportMatchKey.normalize(it.name) == key
                }
            if (category != null) {
                return choice(category, ImportCategoryChoice.Source.MATCHED_BY_NAME)
            }
        }

        // 3. the bucket of the statement itself
        return providerBucket(provider)
    }

    /** the category every unmatched row falls into: the bank's `КАТЕГОРИЯ` */
    fun providerBucket(provider: ImportProvider): ImportCategoryChoice =
        ImportCategoryChoice(
            id = provider.defaultCategoryId,
            name = provider.defaultCategoryName,
            hexColor = provider.defaultCategoryColor,
            source = ImportCategoryChoice.Source.PROVIDER_DEFAULT,
        )

    /** a choice for a category of the cache the user picked by hand */
    fun choice(
        category: FinanceCategory,
        source: ImportCategoryChoice.Source = ImportCategoryChoice.Source.CHOSEN,
    ): ImportCategoryChoice =
        ImportCategoryChoice(
            id = category.id,
            name = category.name,
            hexColor = category.hexColor,
            source = source,
        )

    /**
     * the choices the review screen offers for a row: the bank bucket, every
     * category of the cache, and the one the row resolved to
     */
    fun options(
        row: ParsedStatementRow,
        provider: ImportProvider,
        categories: List<FinanceCategory>,
        assignments: List<FinanceImportAssignment>,
    ): List<ImportCategoryChoice> {
        val wanted = if (row.amount >= 0) TransactionKind.INCOME else TransactionKind.EXPENSE
        val options =
            mutableListOf<ImportCategoryChoice>()
        options += providerBucket(provider)
        options +=
            categories
                // a category of another direction would contradict the amount
                .filter { it.kind == wanted }
                .sortedWith(
                    compareBy(String.CASE_INSENSITIVE_ORDER) { it.name },
                ).map { choice(it) }

        val current = resolve(row, provider, categories, assignments)
        if (options.none { it.id == current.id }) {
            options.add(0, current)
        }
        return options
    }
}
package com.bearmoni.afina.data.model

import java.text.Normalizer
import java.time.Instant
import java.util.Locale
import java.util.UUID

/*
 * The bank agnostic result of reading a statement file.
 *
 * Port of `Caching/Sources/Caching/domain/ImportAssignment.swift` and
 * `Afina/Scene/Import/Parsing/ParsedStatement.swift`: a parser turns a file into
 * a [ParsedStatement]; everything after that (category assignment, the review
 * screen, the cache write) only knows these types, so a parser for another bank
 * is a single new file.
 */

/**
 * Normalization of the text an import assignment is looked up by.
 *
 * The lookup is an exact comparison of the *whole* description, so the only
 * freedom is in the spelling: case, diacritics and runs of whitespace are
 * folded away, everything else has to match.
 */
object ImportMatchKey {
    /** the comparison key of an operation description */
    fun normalize(text: String): String {
        val folded =
            Normalizer
                .normalize(
                    text,
                    Normalizer.Form.NFD,
                ).replace(DIACRITICS, "")
                .lowercase(Locale.ROOT)
        return folded
            .split(WHITESPACE)
            .filter { it.isNotEmpty() }
            .joinToString(" ")
            .trim {
                it.isWhitespace() ||
                    it in PUNCTUATION
            }
    }

    /** the identifier of the assignment of [description] for [provider] */
    fun id(
        provider: String,
        description: String,
    ): String =
        provider + "|" + normalize(description)

    private val DIACRITICS = Regex("\\p{Mn}+")
    private val WHITESPACE = Regex("\\s+")

    /**
     * `CharacterSet.punctuationCharacters` on iOS plus the symbols a bank
     * statement uses at the edges of a description
     */
    private const val PUNCTUATION = "!\"#%&'()*,-./:;?@[\\]_{}¡§«¶·»¿"
}

/**
 * A category the user assigned to the operations described by [matchKey].
 * The `FinanceImportAssignment` of the iOS package.
 */
data class FinanceImportAssignment(
    val provider: String,
    val matchKey: String,
    val categoryId: String,
    /** its name at the time of the assignment: the row still shows something when the category is gone */
    val categoryName: String,
    val updatedAt: Instant = Instant.now(),
) {
    val id: String get() =
        provider + "|" +
            matchKey

    /** the same assignment with another category */
    fun reassigned(
        categoryId: String,
        categoryName: String,
    ): FinanceImportAssignment =
        copy(
            categoryId = categoryId,
            categoryName = categoryName,
            updatedAt = Instant.now(),
        )
}

/**
 * One operation of a statement, exactly as the file describes it.
 *
 * [amount] is positive for money in and negative for money out, [date] is the
 * moment of the operation in the bank's time zone.
 */
data class ParsedStatementRow(
    val date: Instant,
    /** the bank's own category column (`КАТЕГОРИЯ` in a Sber statement) */
    val bankCategory: String,
    /** the operation description, the field an import assignment is matched by */
    val description: String,
    val amount: Double,
    /** the balance after the operation, when the statement reports it */
    val balance: Double? = null,
    val authorizationCode: String? = null,
    val id: String = UUID.randomUUID().toString(),
)

/** Whether the read rows agree with the totals the statement prints. */
enum class DeclaredTotals {
    /** the rows add up to `Пополнение` and `Списание` */
    MATCH,

    /** the rows and the printed totals disagree: the file was misread */
    MISMATCH,

    /** the statement does not declare the totals */
    UNDECLARED,
}

/** A statement read from a file: the account it belongs to and its operations. */
data class ParsedStatement(
    /** the identifier of the parser which produced it (`sber`, …) */
    val providerId: String,
    /** the account the operations belong to, as the statement names it */
    val accountLabel: String,
    val accountNumber: String? = null,
    val ownerName: String? = null,
    val currencyCode: String = "RUB",
    val periodStart: Instant? = null,
    val periodEnd: Instant? = null,
    val openingBalance: Double? = null,
    val closingBalance: Double? = null,
    /** the totals the statement declares, used to notice a misread file */
    val declaredIncome: Double? = null,
    val declaredExpense: Double? = null,
    val rows: List<ParsedStatementRow> =
        emptyList(),
) {
    /** the sum of the rows the parser read as money in */
    val income: Double get() =
        rows
            .filter {
                it.amount >
                    0
            }.sumOf { it.amount }

    /** the sum of the rows the parser read as money out, as a positive number */
    val expense: Double get() =
        kotlin.math.abs(
            rows
                .filter {
                    it.amount <
                        0
                }.sumOf { it.amount },
        )

    /** the verdict on the totals the statement prints at its top */
    val declaredTotals: DeclaredTotals
        get() {
            val declaredIncome =
                declaredIncome
                    ?: return DeclaredTotals.UNDECLARED
            val declaredExpense =
                declaredExpense
                    ?: return DeclaredTotals.UNDECLARED
            val matches =
                kotlin.math.abs(
                    declaredIncome - income,
                ) <
                    0.01 &&
                    kotlin.math.abs(
                        declaredExpense - expense,
                    ) <
                    0.01
            return if (matches) DeclaredTotals.MATCH else DeclaredTotals.MISMATCH
        }
}

/** Port of `StatementImportError`. */
sealed class StatementImportError(
    message: String,
) : Exception(message) {
    /** the file is not a PDF, or its pages carry no text */
    class UnreadableFile :
        StatementImportError("unreadable file")

    /** the parser found no operation in the text */
    class NoOperationsFound :
        StatementImportError("no operations")

    /** there is no account an import could be written to */
    class EmptyAccount :
        StatementImportError("no account")
}
package com.bearmoni.afina.data.model

import java.util.UUID

/**
 * Value types shared by the cache, the network layer and the UI.
 *
 * Mirrors `packages/Caching/Sources/Caching/domain/FinanceModels.swift`.
 */
enum class TransactionKind(val rawValue: String) {
    INCOME("Income"),
    EXPENSE("Expense"),
    TRANSFER("Transfer");

    /**
     * The English label. It equals [rawValue] and is what older screens showed;
     * the API service exchanges [apiValue], so the name a person sees comes from
     * `TransactionKind.localizedTitle(context)` instead.
     */
    val title: String
        get() = rawValue

    /** the amount of an income is summed as a positive flow */
    val isIncome: Boolean
        get() = this == INCOME

    val isExpense: Boolean
        get() = this == EXPENSE

    /** the string the API service exchanges (`Income`, `Expense`, `Transfer`) */
    val apiValue: String
        get() = rawValue

    /** a signed amount gets the sign of the kind: expenses are negative */
    fun signedAmount(magnitude: Double): Double = when (this) {
        INCOME -> kotlin.math.abs(magnitude)
        EXPENSE -> -kotlin.math.abs(magnitude)
        TRANSFER -> magnitude
    }

    companion object {
        fun fromRaw(value: String?): TransactionKind =
            entries.firstOrNull { it.rawValue.equals(value, ignoreCase = true) } ?: EXPENSE

        fun fromApi(value: String?): TransactionKind = fromRaw(value)
    }
}

enum class AccountKind(val rawValue: String) {
    CHECKING("Checking"),
    SAVINGS("Savings"),
    CASH("Cash"),
    CREDIT_CARD("CreditCard"),
    INVESTMENT("Investment");

    /**
     * The English label. `fromTitle` still accepts it for the cached rows; the
     * name a person sees comes from `AccountKind.localizedTitle(context)`.
     */
    val title: String
        get() = when (this) {
            CHECKING -> "Checking"
            SAVINGS -> "Savings"
            CASH -> "Cash"
            CREDIT_CARD -> "Credit card"
            INVESTMENT -> "Investment"
        }

    companion object {
        fun fromRaw(value: String?): AccountKind =
            entries.firstOrNull { it.rawValue == value } ?: CHECKING

        fun fromTitle(value: String?): AccountKind =
            entries.firstOrNull { it.title.equals(value, ignoreCase = true) } ?: CHECKING
    }
}

/** a local representation of an account received from the API service */
data class FinanceAccount(
    val id: String,
    val familyId: String,
    val name: String,
    val kind: AccountKind,
    val currency: String,
    val initialBalance: Double
)

/** a family member a transaction can be attributed to */
data class FinanceUser(
    val id: String,
    val familyId: String,
    val email: String,
    val displayName: String
) {
    /** initials shown in the picker when no name is set */
    val initials: String
        get() = displayName
            .split(' ')
            .filter { it.isNotBlank() }
            .take(2)
            .mapNotNull { it.firstOrNull()?.uppercaseChar() }
            .joinToString("")
            .ifEmpty { "?" }

    companion object {
        /** id of a member which could not be created on the server (offline) */
        fun localId(): String = "local-" + UUID.randomUUID().toString()
    }
}

/**
 * a local representation of a category received from the API service.
 * Categories are read-only here: the app shows them, the API service owns them.
 */
data class FinanceCategory(
    val id: String,
    val name: String,
    /** the colour the API service stores (`#rrggbb`) */
    val hexColor: String = "#64748b",
    /** income and expense categories are distinct (`Category.Type` on the server) */
    val kind: TransactionKind = TransactionKind.EXPENSE
)

/**
 * a local representation of a transaction.
 * Transactions are the only entity the user can modify without a network connection,
 * so every record keeps its own sync state.
 */
data class FinanceTransaction(
    val id: String,
    val accountId: String,
    val categoryId: String? = null,
    val actorUserId: String? = null,
    /** positive for income, negative for expense */
    val amount: Double,
    val date: java.time.Instant,
    val details: String,
    val kind: TransactionKind,
    val targetAccountId: String? = null,
    /** the record was created or modified locally and has to be pushed to the cloud */
    val isDirty: Boolean = true,
    /** the record was deleted locally and the deletion has to be pushed to the cloud */
    val isPendingDeletion: Boolean = false,
    /** the cloud already knows this record: it has to be updated, not created */
    val isServerKnown: Boolean = false
) {
    /** absolute value of the flow, used by the bar diagram */
    val magnitude: Double
        get() = kotlin.math.abs(amount)

    /**
     * case/diacritic insensitive match of the description against the query
     */
    fun matches(query: String): Boolean {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return true
        return details.contains(trimmed, ignoreCase = true) ||
            kind.title.contains(trimmed, ignoreCase = true)
    }

    companion object {
        fun newId(): String = UUID.randomUUID().toString()
    }
}

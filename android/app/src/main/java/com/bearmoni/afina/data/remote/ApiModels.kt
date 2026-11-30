package com.bearmoni.afina.data.remote

import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Instant

/**
 * Wire models of the API service, mirrors `AfinaNet/Finance/FinanceApiService.swift`.
 *
 * `System.Text.Json` writes the enums as their ordinal, so the numbers are part
 * of the API contract and must match the server declaration order.
 */
enum class ApiAccountType(val code: Int, val kind: AccountKind) {
    CHECKING(0, AccountKind.CHECKING),
    SAVINGS(1, AccountKind.SAVINGS),
    CASH(2, AccountKind.CASH),
    CREDIT_CARD(3, AccountKind.CREDIT_CARD),
    INVESTMENT(4, AccountKind.INVESTMENT);

    companion object {
        fun fromOrdinal(value: Int): ApiAccountType =
            entries.firstOrNull { it.code == value } ?: CHECKING

        fun fromKind(kind: AccountKind): ApiAccountType =
            entries.first { it.kind == kind }
    }
}

enum class ApiTransactionType(val code: Int, val kind: TransactionKind) {
    INCOME(0, TransactionKind.INCOME),
    EXPENSE(1, TransactionKind.EXPENSE),
    TRANSFER(2, TransactionKind.TRANSFER);

    companion object {
        fun fromOrdinal(value: Int): ApiTransactionType =
            entries.firstOrNull { it.code == value } ?: EXPENSE

        fun fromKind(kind: TransactionKind): ApiTransactionType =
            entries.first { it.kind == kind }
    }
}

@Serializable
data class AccountDto(
    val id: String,
    val familyId: String,
    val name: String,
    /** the API sends the account kind as the numeric value of its enum */
    val type: Int,
    val currency: String,
    val initialBalance: Double
) {
    val kind: AccountKind get() = ApiAccountType.fromOrdinal(type).kind

    fun toModel(): FinanceAccount = FinanceAccount(
        id = id,
        familyId = familyId,
        name = name,
        kind = kind,
        currency = currency,
        initialBalance = initialBalance
    )

    companion object {
        fun from(model: FinanceAccount): AccountDto = AccountDto(
            id = model.id,
            familyId = model.familyId,
            name = model.name,
            type = ApiAccountType.fromKind(model.kind).code,
            currency = model.currency,
            initialBalance = model.initialBalance
        )
    }
}

/** `CreateAccountRequest` / `UpdateAccountRequest` on the API service side */
@Serializable
data class AccountPayload(
    val familyId: String,
    val name: String,
    val type: Int,
    val currency: String,
    val initialBalance: Double
) {
    companion object {
        fun from(model: FinanceAccount): AccountPayload = AccountPayload(
            familyId = model.familyId,
            name = model.name,
            type = ApiAccountType.fromKind(model.kind).code,
            currency = model.currency,
            initialBalance = model.initialBalance
        )
    }
}

/** A family member a transaction can be attributed to (`api/users`). */
@Serializable
data class UserDto(
    val id: String,
    val familyId: String,
    val email: String,
    val displayName: String
) {
    fun toModel(): FinanceUser = FinanceUser(
        id = id,
        familyId = familyId,
        email = email,
        displayName = displayName
    )
}

/** `CreateUserRequest` on the API service side */
@Serializable
data class CreateUserPayload(
    val displayName: String,
    val email: String? = null
)

/**
 * A spending / income category of the API service (`api/categories`).
 * The name is optional so a renamed or deleted category never fails the sync.
 */
@Serializable
data class CategoryDto(
    val id: String,
    val name: String = "",
    /** the API sends the transaction type of the category as its ordinal */
    val type: Int = 1,
    val hexColor: String = "#64748b"
) {
    fun toModel(): FinanceCategory = FinanceCategory(
        id = id,
        name = name,
        hexColor = hexColor,
        kind = ApiTransactionType.fromOrdinal(type).kind
    )
}

@Serializable
data class TransactionDto(
    val id: String,
    val accountId: String,
    val categoryId: String? = null,
    val actorUserId: String? = null,
    val amount: Double,
    /** ISO-8601 timestamp emitted by the .NET service */
    val date: String,
    val description: String,
    /** the API sends the transaction kind as the numeric value of its enum */
    val type: Int,
    val targetAccountId: String? = null
) {
    val dateInstant: Instant get() = ApiDates.parse(date)

    val kind: TransactionKind get() = ApiTransactionType.fromOrdinal(type).kind

    fun toModel(): FinanceTransaction = FinanceTransaction(
        id = id,
        accountId = accountId,
        categoryId = categoryId,
        actorUserId = actorUserId,
        amount = amount,
        date = dateInstant,
        details = description,
        kind = kind,
        targetAccountId = targetAccountId,
        isDirty = false
    )

    companion object {
        fun from(model: FinanceTransaction): TransactionDto = TransactionDto(
            id = model.id,
            accountId = model.accountId,
            categoryId = model.categoryId,
            actorUserId = model.actorUserId,
            amount = model.amount,
            date = ApiDates.format(model.date),
            description = model.details,
            type = ApiTransactionType.fromKind(model.kind).code,
            targetAccountId = model.targetAccountId
        )
    }
}

/** the payload the API service expects for create/update */
@Serializable
data class TransactionPayload(
    /** omitted when null, so an update body carries no id */
    val id: String? = null,
    val accountId: String,
    val categoryId: String? = null,
    val actorUserId: String? = null,
    val amount: Double,
    val date: String,
    val description: String,
    val type: Int,
    val targetAccountId: String? = null
) {
    companion object {
        fun from(model: FinanceTransaction, includeId: Boolean): TransactionPayload = TransactionPayload(
            id = if (includeId) model.id else null,
            accountId = model.accountId,
            categoryId = model.categoryId,
            actorUserId = model.actorUserId,
            amount = model.amount,
            date = ApiDates.format(model.date),
            description = model.details,
            type = ApiTransactionType.fromKind(model.kind).code,
            targetAccountId = model.targetAccountId
        )
    }
}

// MARK: - Keycloak payloads

@Serializable
data class TokenResponse(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String? = null,
    @SerialName("token_type") val tokenType: String? = null,
    @SerialName("expires_in") val expiresIn: Double? = null
) {
    fun asToken(): AuthToken = AuthToken(
        accessToken = accessToken,
        refreshToken = refreshToken,
        tokenType = tokenType ?: "Bearer",
        expiresAt = expiresIn?.let { Instant.now().plusMillis((it * 1000).toLong()) }
    )
}

@Serializable
data class UserInfoResponse(
    val sub: String? = null,
    val email: String? = null,
    val name: String? = null,
    @SerialName("preferred_username") val preferredUsername: String? = null
) {
    fun asUser(): LoggedInUser = LoggedInUser(
        login = preferredUsername ?: email ?: sub ?: "user",
        email = email,
        name = name
    )
}

@Serializable
data class KeycloakErrorResponse(
    val error: String? = null,
    @SerialName("error_description") val errorDescription: String? = null
)

/** shared JSON settings: unknown fields are ignored, missing ones use defaults */
val ApiJson: Json = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    coerceInputValues = true
    encodeDefaults = true
    isLenient = true
}

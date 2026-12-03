package com.bearmoni.afina.data.local

import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceImportAssignment
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import java.time.Instant

/**
 * Conversion between the Room entities and the value types,
 * the counterpart of `Caching/EntityMapping.swift`.
 */
fun FinanceAccount.toEntity(): AccountEntity =
    AccountEntity(
        id = id,
        familyId = familyId,
        name = name,
        type = kind.rawValue,
        currency = currency,
        initialBalance = initialBalance,
    )

fun AccountEntity.toModel(): FinanceAccount =
    FinanceAccount(
        id = id,
        familyId = familyId,
        name = name,
        kind = AccountKind.fromRaw(type),
        currency = currency.ifEmpty { "EUR" },
        initialBalance = initialBalance,
    )

fun FinanceUser.toEntity(): UserEntity =
    UserEntity(
        id = id,
        familyId = familyId,
        email = email,
        displayName = displayName,
    )

fun UserEntity.toModel(): FinanceUser =
    FinanceUser(
        id = id,
        familyId = familyId,
        email = email,
        displayName = displayName,
    )

fun FinanceCategory.toEntity(): CategoryEntity =
    CategoryEntity(
        id = id,
        name = name,
        hexColor = hexColor,
        type = kind.rawValue,
    )

fun CategoryEntity.toModel(): FinanceCategory =
    FinanceCategory(
        id = id,
        name = name,
        hexColor = hexColor,
        kind = TransactionKind.fromRaw(type),
    )

fun FinanceTransaction.toEntity(): TransactionEntity =
    TransactionEntity(
        id = id,
        accountId = accountId,
        categoryId = categoryId,
        actorUserId = actorUserId,
        amount = amount,
        date = date.toEpochMilli(),
        details = details,
        type = kind.rawValue,
        targetAccountId = targetAccountId,
        isDirty = isDirty || isPendingDeletion,
        isDeletedLocally = isPendingDeletion,
        isServerKnown = isServerKnown,
    )

fun TransactionEntity.toModel(): FinanceTransaction =
    FinanceTransaction(
        id = id,
        accountId = accountId,
        categoryId = categoryId,
        actorUserId = actorUserId,
        amount = amount,
        date = Instant.ofEpochMilli(date),
        details = details,
        kind = TransactionKind.fromRaw(type),
        targetAccountId = targetAccountId,
        isDirty = isDirty,
        isPendingDeletion = isDeletedLocally,
        isServerKnown = isServerKnown,
    )

fun FinanceImportAssignment.toEntity(): ImportAssignmentEntity =
    ImportAssignmentEntity(
        id = id,
        provider = provider,
        matchKey = matchKey,
        categoryId = categoryId,
        categoryName = categoryName,
        updatedAt = updatedAt.toEpochMilli(),
    )

fun ImportAssignmentEntity.toModel(): FinanceImportAssignment =
    FinanceImportAssignment(
        provider = provider,
        matchKey = matchKey,
        categoryId = categoryId,
        categoryName = categoryName,
        updatedAt = Instant.ofEpochMilli(updatedAt),
    )
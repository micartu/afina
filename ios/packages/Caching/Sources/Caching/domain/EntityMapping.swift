//
//  EntityMapping.swift
//  Caching
//
//  Conversion between the CoreData entities and the value types.
//

import CoreData
import Foundation

// MARK: - Account

extension FinanceUser {
    init?(entity: CUserMemberEntity?) {
        guard let entity = entity,
              let id = entity.id
        else { return nil }
        self.init(
            id: id,
            familyId: entity.familyId ?? "",
            email: entity.email ?? "",
            displayName: entity.displayName ?? ""
        )
    }

    func fill(_ entity: CUserMemberEntity) {
        entity.id = id
        entity.familyId = familyId
        entity.email = email
        entity.displayName = displayName
    }
}

extension FinanceAccount {
    init?(entity: CAccountEntity?) {
        guard let entity = entity,
              let id = entity.id
        else { return nil }
        self.init(
            id: id,
            familyId: entity.familyId ?? "",
            name: entity.name ?? "",
            kind: AccountKind(rawValue: entity.type ?? "") ?? .checking,
            currency: entity.currency ?? "RUB",
            initialBalance: entity.initialBalance?.doubleValue ?? 0,
            creditLimit: entity.creditLimit?.doubleValue
        )
    }

    func fill(_ entity: CAccountEntity) {
        entity.id = id
        entity.familyId = familyId
        entity.name = name
        entity.type = kind.rawValue
        entity.currency = currency
        entity.initialBalance = NSDecimalNumber(value: initialBalance)
        entity.creditLimit = creditLimit.map { NSDecimalNumber(value: $0) }
    }
}

// MARK: - Transaction

extension FinanceTransaction {
    init?(entity: CTransactionEntity?) {
        guard let entity = entity,
              let id = entity.id,
              !entity.isDeleted
        else { return nil }
        self.init(
            id: id,
            accountId: entity.accountId ?? "",
            categoryId: entity.categoryId,
            actorUserId: entity.actorUserId,
            amount: entity.amount?.doubleValue ?? 0,
            date: entity.date ?? .distantPast,
            details: entity.descriptionText ?? "",
            kind: TransactionKind(rawValue: entity.type ?? "") ?? .expense,
            targetAccountId: entity.targetAccountId,
            isDirty: entity.isDirty,
            isPendingDeletion: entity.isDeletedLocally,
            isServerKnown: entity.isServerKnown
        )
    }

    func fill(_ entity: CTransactionEntity) {
        entity.id = id
        entity.accountId = accountId
        entity.categoryId = categoryId
        entity.actorUserId = actorUserId
        entity.amount = NSDecimalNumber(value: amount)
        entity.date = date
        entity.dateKey = Self.dateKey(for: date)
        entity.descriptionText = details
        entity.type = kind.rawValue
        entity.targetAccountId = targetAccountId
        entity.isDirty = isDirty || isPendingDeletion
        entity.isDeletedLocally = isPendingDeletion
    }

    /// a sortable textual representation of the date, which keeps the
    /// CoreData string index usable for the date range queries
    static func dateKey(for date: Date) -> String {
        let comps = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day],
            from: date
        )
        return String(
            format: "%04d-%02d-%02d",
            comps.year ?? 0,
            comps.month ?? 0,
            comps.day ?? 0
        )
    }
}

// MARK: - Category

extension FinanceCategory {
    init?(entity: CCategoryEntity?) {
        guard let entity = entity,
              let id = entity.id
        else { return nil }
        self.init(
            id: id,
            name: entity.name ?? "",
            hexColor: entity.hexColor ?? "#64748b",
            kind: TransactionKind(rawValue: entity.type ?? "") ?? .expense
        )
    }

    func fill(_ entity: CCategoryEntity) {
        entity.id = id
        entity.name = name
        entity.hexColor = hexColor
        entity.type = kind.rawValue
    }
}

// MARK: - Import assignment

extension FinanceImportAssignment {
    init?(entity: CImportAssignmentEntity?) {
        guard let entity = entity,
              let provider = entity.provider,
              let matchKey = entity.matchKey,
              let categoryId = entity.categoryId
        else { return nil }
        self.init(
            provider: provider,
            matchKey: matchKey,
            categoryId: categoryId,
            categoryName: entity.categoryName ?? "",
            updatedAt: entity.updatedAt ?? .distantPast
        )
    }

    func fill(_ entity: CImportAssignmentEntity) {
        entity.id = id
        entity.provider = provider
        entity.matchKey = matchKey
        entity.categoryId = categoryId
        entity.categoryName = categoryName
        entity.updatedAt = updatedAt
    }
}

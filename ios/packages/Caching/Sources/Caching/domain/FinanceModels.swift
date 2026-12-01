//
//  FinanceModels.swift
//  Caching
//
//  Value types shared by the cache, the network layer and the UI.
//

import Foundation

// MARK: - enums

public enum TransactionKind: String, Codable, CaseIterable, Sendable {
    case income = "Income"
    case expense = "Expense"
    case transfer = "Transfer"

    public var title: String {
        rawValue
    }

    /// the amount of an income is summed as a positive flow
    public var isIncome: Bool {
        self == .income
    }

    /// the string the API service exchanges (`Income`, `Expense`, `Transfer`)
    public var apiValue: String {
        rawValue
    }

    /// a signed amount gets the sign of the kind: expenses are negative
    public func signedAmount(_ magnitude: Double) -> Double {
        switch self {
        case .income: return abs(magnitude)
        case .expense: return -abs(magnitude)
        case .transfer: return magnitude
        }
    }

    public var isExpense: Bool {
        self == .expense
    }
}

public enum AccountKind: String, Codable, CaseIterable, Sendable {
    case checking = "Checking"
    case savings = "Savings"
    case cash = "Cash"
    case creditCard = "CreditCard"
    case investment = "Investment"

    public var title: String {
        switch self {
        case .checking: return "Checking"
        case .savings: return "Savings"
        case .cash: return "Cash"
        case .creditCard: return "Credit card"
        case .investment: return "Investment"
        }
    }

    public init(apiValue: String) {
        self = AccountKind(rawValue: apiValue) ?? .checking
    }

    /// only a credit card has a spending limit and a debt to show
    public var isCreditCard: Bool {
        self == .creditCard
    }

    public var image: String {
        switch self {
        case .checking: return "building.columns"
        case .savings: return "banknote"
        case .cash: return "wallet.pass"
        case .creditCard: return "creditcard"
        case .investment: return "chart.line.uptrend.xyaxis"
        }
    }
}

// MARK: - entities

/// a local representation of an account received from the API service
public struct FinanceAccount: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var familyId: String
    public var name: String
    public var kind: AccountKind
    public var currency: String
    public var initialBalance: Double
    /// maximum the issuer granted; only a credit card carries one
    public var creditLimit: Double?

    public init(
        id: String,
        familyId: String,
        name: String,
        kind: AccountKind,
        currency: String,
        initialBalance: Double,
        creditLimit: Double? = nil
    ) {
        self.id = id
        self.familyId = familyId
        self.name = name
        self.kind = kind
        self.currency = currency
        self.initialBalance = initialBalance
        self.creditLimit = kind.isCreditCard ? creditLimit : nil
    }

    /// the credit card view of the account at `balance`, `nil` for every other kind
    public func creditPosition(balance: Double) -> CreditCardPosition? {
        guard kind.isCreditCard else { return nil }
        return CreditCardPosition(limit: creditLimit, balance: balance)
    }
}

/// Where a credit card stands: how much of the granted limit is used and how much is left.
/// The card balance follows the app convention (expenses are negative), so a debt is the
/// negative balance and the available amount is what remains of the limit above it.
public struct CreditCardPosition: Equatable, Sendable {
    /// the limit the issuer granted, `nil` when the card has none recorded yet
    public let limit: Double?
    /// what is owed right now, always a positive amount
    public let debt: Double

    public init(limit: Double?, balance: Double) {
        self.limit = limit
        debt = max(0, -balance)
    }

    /// the part of the limit which can still be spent, `nil` without a recorded limit
    public var available: Double? {
        guard let limit else { return nil }
        return limit - debt
    }

    /// share of the limit in use, clamped to `0...1` for the progress bar
    public var usedFraction: Double {
        guard let limit, limit > 0 else { return 0 }
        return min(max(debt / limit, 0), 1)
    }

    /// the card is over its limit, for example after interest was posted
    public var isOverLimit: Bool {
        guard let limit else { return false }
        return debt > limit
    }
}

/// a family member a transaction can be attributed to
public struct FinanceUser: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var familyId: String
    public var email: String
    public var displayName: String

    public init(id: String, familyId: String, email: String, displayName: String) {
        self.id = id
        self.familyId = familyId
        self.email = email
        self.displayName = displayName
    }

    /// initials shown in the picker when no name is set
    public var initials: String {
        let parts = displayName.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "?" : letters.joined().uppercased()
    }
}

/// a local representation of a category received from the API service.
/// Categories are read-only here: the app shows them, the API service owns them.
public struct FinanceCategory: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    /// the colour the API service stores (`#rrggbb`)
    public var hexColor: String
    /// income and expense categories are distinct (`Category.Type` on the server)
    public var kind: TransactionKind

    public init(
        id: String,
        name: String,
        hexColor: String = "#64748b",
        kind: TransactionKind = .expense
    ) {
        self.id = id
        self.name = name
        self.hexColor = hexColor
        self.kind = kind
    }
}

/// a local representation of a transaction.
/// Transactions are the only entity the user can modify without a network connection,
/// so every record keeps its own sync state.
public struct FinanceTransaction: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var accountId: String
    public var categoryId: String?
    public var actorUserId: String?
    /// positive for income, negative for expense
    public var amount: Double
    public var date: Date
    public var details: String
    public var kind: TransactionKind
    public var targetAccountId: String?
    /// the record was created or modified locally and has to be pushed to the cloud
    public var isDirty: Bool
    /// the record was deleted locally and the deletion has to be pushed to the cloud
    public var isPendingDeletion: Bool
    /// the cloud already knows this record: it has to be updated, not created
    public var isServerKnown: Bool

    public init(
        id: String,
        accountId: String,
        categoryId: String? = nil,
        actorUserId: String? = nil,
        amount: Double,
        date: Date,
        details: String,
        kind: TransactionKind,
        targetAccountId: String? = nil,
        isDirty: Bool = true,
        isPendingDeletion: Bool = false,
        isServerKnown: Bool = false
    ) {
        self.id = id
        self.accountId = accountId
        self.categoryId = categoryId
        self.actorUserId = actorUserId
        self.amount = amount
        self.date = date
        self.details = details
        self.kind = kind
        self.targetAccountId = targetAccountId
        self.isDirty = isDirty
        self.isPendingDeletion = isPendingDeletion
        self.isServerKnown = isServerKnown
    }

    /// absolute value of the flow, used by the bar diagram
    public var magnitude: Double {
        abs(amount)
    }
}

// MARK: - helpers

public extension FinanceTransaction {
    /// case/diacritic insensitive match of the description against the query
    func matches(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return details.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            || kind.title.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}

//
//  ReportsViewState.swift
//  Afina
//

import Caching
import Foundation

// MARK: - grouping

/// One of the dimensions the operations of the report can be grouped by.
///
/// The order of the cases is also the order of the levels of the resulting
/// list: categories first, then users, then accounts.
enum ReportGrouping: String, CaseIterable, Identifiable, Hashable {
    case category
    case user
    case account

    var id: String { rawValue }

    var title: String {
        switch self {
        case .category: return L10n.t("reports.grouping.category")
        case .user: return L10n.t("reports.grouping.user")
        case .account: return L10n.t("reports.grouping.account")
        }
    }

    var symbolName: String {
        switch self {
        case .category: return "tag"
        case .user: return "person"
        case .account: return "creditcard"
        }
    }

    /// every dimension is on: the screen opens on the full report
    static let defaultSelection: Set<ReportGrouping> = Set(allCases)

    /// the levels of the list, in the order they are nested
    static func ordered(_ selection: Set<ReportGrouping>) -> [ReportGrouping] {
        allCases.filter { selection.contains($0) }
    }
}

// MARK: - period

/// The period of the report.
///
/// ``lastMonth`` is the default: the first day of the current month through
/// today, which is what the report opens on.
enum ReportPeriod: String, CaseIterable, Identifiable, Hashable {
    case lastMonth
    case previousMonth
    case lastThreeMonths
    case currentYear
    case previousYear

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lastMonth: return L10n.t("range.lastMonth")
        case .previousMonth: return L10n.t("reports.period.previousMonth")
        case .lastThreeMonths: return L10n.t("range.lastThreeMonths")
        case .currentYear: return L10n.t("range.currentYear")
        case .previousYear: return L10n.t("reports.period.previousYear")
        }
    }

    /// the interval the operations are filtered by
    func interval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval {
        let end = calendar.startOfDay(for: now).addingTimeInterval(24 * 60 * 60)
        switch self {
        case .lastMonth:
            let from = calendar.dateInterval(of: .month, for: now)?.start ?? now
            return DateInterval(start: from, end: end)
        case .previousMonth:
            let previous = calendar.date(byAdding: .month, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .month, for: previous) ?? fallback(now)
        case .lastThreeMonths:
            let previous = calendar.date(byAdding: .month, value: -2, to: now) ?? now
            let from = calendar.dateInterval(of: .month, for: previous)?.start ?? previous
            return DateInterval(start: from, end: end)
        case .currentYear:
            let from = calendar.dateInterval(of: .year, for: now)?.start ?? now
            return DateInterval(start: from, end: end)
        case .previousYear:
            let previous = calendar.date(byAdding: .year, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .year, for: previous) ?? fallback(now)
        }
    }

    private func fallback(_ now: Date) -> DateInterval {
        DateInterval(start: now, duration: 0)
    }
}

// MARK: - rows

/// One line of the report: a group header or an operation.
enum ReportRow: Identifiable, Hashable {
    case group(ReportGroup)
    case operation(ReportOperation)

    var id: String {
        switch self {
        case .group(let group): return "g:" + group.id
        case .operation(let operation): return "o:" + operation.transaction.id
        }
    }
}

/// The header of a group of operations.
struct ReportGroup: Identifiable, Hashable {
    /// the path through the grouped dimensions, unique per group
    let id: String
    /// how deeply the group is nested, `0` for the top level
    let depth: Int
    let dimension: ReportGrouping
    let title: String
    /// the signed sum of the operations of the group
    let total: Double
    let count: Int
}

/// An operation inside the innermost group.
struct ReportOperation: Identifiable, Hashable {
    let transaction: FinanceTransaction
    let depth: Int

    var id: String { transaction.id }
}

// MARK: - state

struct ReportsViewState {
    static var initial = ReportsViewState()

    var isLoading = true
    var period: ReportPeriod = .lastMonth
    var grouping: Set<ReportGrouping> = ReportGrouping.defaultSelection

    /// the family member the report is limited to, `nil` shows every member
    var userFilter: String?
    /// the members the filter offers, sorted by name
    var members: [FinanceUser] = []

    var rows: [ReportRow] = []
    var operations: Int = 0
    /// the signed sum of the shown operations
    var total: Double = 0
    var income: Double = 0
    var expense: Double = 0
    var currency: String = ""

    /// the resolved period, so the buttons never hide which days are shown
    var periodText: String {
        let interval = period.interval()
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: interval.start)
            + " – "
            + formatter.string(from: interval.end.addingTimeInterval(-1))
    }
}

// MARK: - builder

/// Turns the cached records into the lines of the report.
///
/// It is a plain function of its inputs so the numbering, the order and the
/// sums are easy to check.
enum ReportsBuilder {
    static func rows(
        transactions: [FinanceTransaction],
        users: [FinanceUser],
        accounts: [FinanceAccount],
        categories: [FinanceCategory],
        grouping: Set<ReportGrouping>,
        interval: DateInterval,
        userFilter: String? = nil
    ) -> [ReportRow] {
        let levels = ReportGrouping.ordered(grouping)
        let filtered = shown(transactions: transactions, interval: interval, userFilter: userFilter)

        guard !filtered.isEmpty else { return [] }
        guard !levels.isEmpty else {
            return filtered
                .sorted(by: newestFirst)
                .map { .operation(ReportOperation(transaction: $0, depth: 0)) }
        }

        let names = ResolvedNames(users: users, accounts: accounts, categories: categories)
        var rows: [ReportRow] = []
        append(
            transactions: filtered,
            levels: levels[...],
            depth: 0,
            path: [],
            names: names,
            rows: &rows
        )
        return rows
    }

    /// The operations the report is made of: the period and the member filter.
    ///
    /// The screen shows the sums of exactly these records, so the two cannot
    /// drift apart.
    static func shown(
        transactions: [FinanceTransaction],
        interval: DateInterval,
        userFilter: String?
    ) -> [FinanceTransaction] {
        transactions.filter { transaction in
            guard interval.contains(transaction.date) else { return false }
            guard let userFilter else { return true }
            return transaction.actorUserId == userFilter
        }
    }

    // MARK: private

    private static func append(
        transactions: [FinanceTransaction],
        levels: ArraySlice<ReportGrouping>,
        depth: Int,
        path: [String],
        names: ResolvedNames,
        rows: inout [ReportRow]
    ) {
        guard let dimension = levels.first else {
            rows += transactions
                .sorted(by: newestFirst)
                .map { .operation(ReportOperation(transaction: $0, depth: depth)) }
            return
        }

        let buckets = Dictionary(grouping: transactions) { names.key(of: $0, dimension) }
        let sorted = buckets
            .map { key, value -> (key: String, title: String, total: Double, items: [FinanceTransaction]) in
                (
                    key: key,
                    title: names.title(of: key, dimension),
                    total: value.reduce(0) { $0 + $1.amount },
                    items: value
                )
            }
            .sorted { lhs, rhs in
                if abs(lhs.total) != abs(rhs.total) { return abs(lhs.total) > abs(rhs.total) }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }

        for bucket in sorted {
            let groupPath = path + [bucket.key]
            rows.append(
                .group(
                    ReportGroup(
                        id: groupPath.joined(separator: "/"),
                        depth: depth,
                        dimension: dimension,
                        title: bucket.title,
                        total: bucket.total,
                        count: bucket.items.count
                    )
                )
            )
            append(
                transactions: bucket.items,
                levels: levels.dropFirst(),
                depth: depth + 1,
                path: groupPath,
                names: names,
                rows: &rows
            )
        }
    }

    private static func newestFirst(_ lhs: FinanceTransaction, _ rhs: FinanceTransaction) -> Bool {
        if lhs.date != rhs.date { return lhs.date > rhs.date }
        return lhs.details.localizedCaseInsensitiveCompare(rhs.details) == .orderedAscending
    }

    /// the display names of the grouped records, resolved once per report
    private struct ResolvedNames {
        let userNames: [String: String]
        let accountNames: [String: String]
        let categoryNames: [String: String]

        init(users: [FinanceUser], accounts: [FinanceAccount], categories: [FinanceCategory]) {
            userNames = Dictionary(users.map { ($0.id, $0.displayName) }) { first, _ in first }
            accountNames = Dictionary(accounts.map { ($0.id, $0.name) }) { first, _ in first }
            categoryNames = Dictionary(categories.map { ($0.id, $0.name) }) { first, _ in first }
        }

        /// a stable key of the bucket the operation falls into
        func key(of transaction: FinanceTransaction, _ dimension: ReportGrouping) -> String {
            switch dimension {
            case .category: return transaction.categoryId ?? Self.none
            case .user: return transaction.actorUserId ?? Self.none
            case .account: return transaction.accountId
            }
        }

        func title(of key: String, _ dimension: ReportGrouping) -> String {
            if key == Self.none {
                switch dimension {
                case .category: return L10n.t("reports.noCategory")
                case .user: return L10n.t("reports.noUser")
                case .account: return L10n.t("reports.noAccount")
                }
            }
            switch dimension {
            case .category: return categoryNames[key] ?? L10n.t("reports.unknownCategory")
            case .user: return userNames[key] ?? L10n.t("reports.unknownUser")
            case .account: return accountNames[key] ?? L10n.t("reports.unknownAccount")
            }
        }

        /// the key of the records that carry no value for the dimension
        static let none = "none"
    }
}

// MARK: - summaries

extension Array where Element == FinanceTransaction {
    /// the signed sum, the income and the expense of the operations
    var reportSums: (total: Double, income: Double, expense: Double) {
        reduce(into: (total: 0, income: 0, expense: 0)) { sums, transaction in
            sums.total += transaction.amount
            switch transaction.kind {
            case .income: sums.income += transaction.amount
            case .expense: sums.expense += transaction.amount
            case .transfer: break
            }
        }
    }
}
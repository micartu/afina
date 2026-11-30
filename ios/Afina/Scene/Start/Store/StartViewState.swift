//
//  StartViewState.swift
//  Afina
//

import Caching
import Foundation

/// The range buttons under the bar diagram.
enum ChartRange: String, CaseIterable, Identifiable, Hashable {
    case currentMonth
    case lastMonth
    case lastThreeMonths
    case currentYear
    case lastYear

    var id: String { rawValue }

    var title: String {
        switch self {
        case .currentMonth: return L10n.t("range.currentMonth")
        case .lastMonth: return L10n.t("range.lastMonth")
        case .lastThreeMonths: return L10n.t("range.lastThreeMonths")
        case .currentYear: return L10n.t("range.currentYear")
        case .lastYear: return L10n.t("range.lastYear")
        }
    }

    /// the interval shown by the diagram and used to filter the operations
    func interval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval {
        switch self {
        case .currentMonth:
            return calendar.dateInterval(of: .month, for: now) ?? fallback(now)
        case .lastMonth:
            let previous = calendar.date(byAdding: .month, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .month, for: previous) ?? fallback(now)
        case .lastThreeMonths:
            let start = calendar.date(byAdding: .month, value: -2, to: now) ?? now
            let from = calendar.dateInterval(of: .month, for: start)?.start ?? start
            let to = calendar.dateInterval(of: .month, for: now)?.end ?? now
            return DateInterval(start: from, end: to)
        case .currentYear:
            return calendar.dateInterval(of: .year, for: now) ?? fallback(now)
        case .lastYear:
            let previous = calendar.date(byAdding: .year, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .year, for: previous) ?? fallback(now)
        }
    }

    private func fallback(_ now: Date) -> DateInterval {
        DateInterval(start: now, duration: 0)
    }

    /// one bar per day / month / year depending on the span
    var bucket: Calendar.Component {
        switch self {
        case .currentMonth, .lastMonth, .lastThreeMonths: return .day
        case .currentYear, .lastYear: return .month
        }
    }
}

// MARK: - filter

/// The extra filters of the start screen.
///
/// The range buttons pick the period; the filter sheet narrows the operations
/// down to one account and/or one family member, or replaces the period with a
/// custom interval. Every chosen filter narrows the list, the totals and the
/// bar diagram at once.
struct StartFilter: Hashable {
    /// the account the operations are limited to, `nil` for every account
    var accountId: String?
    /// the family member the operations are limited to, `nil` for everyone
    var userId: String?
    /// the first day of the custom period, `nil` while the range buttons are used
    var startDate: Date?
    /// the last day of the custom period, included in the period
    var endDate: Date?

    static let none = StartFilter()

    var isDateActive: Bool { startDate != nil || endDate != nil }

    /// at least one filter is chosen: the filter button is tinted then
    var isActive: Bool { accountId != nil || userId != nil || isDateActive }

    /// the interval of the custom period, `nil` while the range buttons are used
    func interval(calendar: Calendar = .current) -> DateInterval? {
        guard let startDate else { return nil }
        // one open end is enough: a single day is the smallest period
        let lastDay = endDate ?? startDate
        let start = calendar.startOfDay(for: min(startDate, lastDay))
        let last = calendar.startOfDay(for: max(startDate, lastDay))
        guard let end = calendar.date(byAdding: .day, value: 1, to: last) else { return nil }
        return DateInterval(start: start, end: end)
    }
}

/// A single green/red bar of the money flow diagram.
struct FlowBucket: Identifiable, Hashable {
    let id: String
    let date: Date
    let title: String
    var income: Double
    var expense: Double

    var net: Double { income - expense }
    var isEmpty: Bool { income == 0 && expense == 0 }
}

struct StartViewState {
    static var initial = StartViewState()

    var query = ""
    var range: ChartRange = .currentMonth
    var filter = StartFilter.none
    var isLoading = true

    var allTransactions: [FinanceTransaction] = []
    var accountsById: [String: FinanceAccount] = [:]
    var users: [FinanceUser] = []

    /// the period of the screen: the custom one of the filter sheet wins over
    /// the range buttons
    var interval: DateInterval {
        filter.interval() ?? range.interval()
    }

    /// the period the diagram is bucketed by: a custom period is not one of the
    /// ranges, so its granularity follows its own length
    var bucketComponent: Calendar.Component {
        guard let custom = filter.interval() else { return range.bucket }
        return Self.bucketComponent(for: custom)
    }

    /// the range button to highlight, none while a custom period is chosen
    var selectedRange: ChartRange? {
        filter.isDateActive ? nil : range
    }

    /// the operations of the period, before the search and the filters
    var filteredByRange: [FinanceTransaction] {
        let interval = interval
        return allTransactions.filter { interval.contains($0.date) }
    }

    /// the operations left after the period, the search and the filters.
    /// Everything the screen shows — the rows, the totals and the diagram —
    /// is derived from this list.
    var filteredTransactions: [FinanceTransaction] {
        filteredByRange.filter { transaction in
            guard transaction.matches(query) else { return false }
            if let accountId = filter.accountId,
               transaction.accountId != accountId,
               transaction.targetAccountId != accountId {
                return false
            }
            if let userId = filter.userId, transaction.actorUserId != userId {
                return false
            }
            return true
        }
    }

    var visibleTransactions: [FinanceTransaction] {
        filteredTransactions
    }

    var buckets: [FlowBucket] {
        Self.makeBuckets(from: filteredTransactions, interval: interval, component: bucketComponent)
    }

    var totalIncome: Double {
        filteredTransactions.filter { $0.kind.isIncome }.reduce(0) { $0 + abs($1.amount) }
    }

    var totalExpense: Double {
        filteredTransactions.filter { $0.kind.isExpense }.reduce(0) { $0 + abs($1.amount) }
    }

    /// the accounts the filter sheet offers, by name
    var accounts: [FinanceAccount] {
        accountsById.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func accountName(for transaction: FinanceTransaction) -> String? {
        accountsById[transaction.accountId]?.name
    }

    var currencyCode: String {
        accountsById.values.first?.currency ?? "EUR"
    }
}

extension StartViewState {
    /// a custom period is not one of the ranges: a day per bar up to two
    /// months, a month per bar up to three years, a year per bar beyond that
    static func bucketComponent(for interval: DateInterval) -> Calendar.Component {
        let day: TimeInterval = 24 * 60 * 60
        if interval.duration <= 62 * day { return .day }
        if interval.duration <= 3 * 365 * day { return .month }
        return .year
    }

    /// groups the records into the buckets of the period
    static func makeBuckets(
        from transactions: [FinanceTransaction],
        range: ChartRange,
        calendar: Calendar = .current
    ) -> [FlowBucket] {
        makeBuckets(
            from: transactions,
            interval: range.interval(),
            component: range.bucket,
            calendar: calendar
        )
    }

    /// groups the records into the buckets of `interval`
    static func makeBuckets(
        from transactions: [FinanceTransaction],
        interval: DateInterval,
        component: Calendar.Component,
        calendar: Calendar = .current
    ) -> [FlowBucket] {
        // all buckets of the interval, so empty days stay visible
        var keys = [Date]()
        var cursor = interval.start
        while cursor < interval.end {
            guard let next = calendar.date(byAdding: component, value: 1, to: cursor) else { break }
            keys.append(cursor)
            cursor = next
        }

        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = component == .day ? "d" : "MMM"

        var buckets = keys.map { date -> FlowBucket in
            let fullKey: String = {
                let keyFormatter = DateFormatter()
                keyFormatter.dateFormat = "yyyy-MM-dd HH:mm"
                return keyFormatter.string(from: date)
            }()
            return FlowBucket(id: fullKey, date: date, title: formatter.string(from: date), income: 0, expense: 0)
        }

        for transaction in transactions {
            guard let index = buckets.firstIndex(where: {
                calendar.isDate($0.date, equalTo: transaction.date, toGranularity: component)
            }) else { continue }

            switch transaction.kind {
            case .income:
                buckets[index].income += abs(transaction.amount)
            case .expense:
                buckets[index].expense += abs(transaction.amount)
            case .transfer:
                continue
            }
        }

        return buckets
    }
}

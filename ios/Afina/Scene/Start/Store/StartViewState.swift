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
    var isLoading = true

    var allTransactions: [FinanceTransaction] = []
    var accountsById: [String: FinanceAccount] = [:]

    var filteredByRange: [FinanceTransaction] {
        let interval = range.interval()
        return allTransactions.filter { interval.contains($0.date) }
    }

    var visibleTransactions: [FinanceTransaction] {
        filteredByRange.filter { $0.matches(query) }
    }

    var buckets: [FlowBucket] {
        Self.makeBuckets(from: filteredByRange, range: range)
    }

    var totalIncome: Double {
        filteredByRange.filter { $0.kind.isIncome }.reduce(0) { $0 + abs($1.amount) }
    }

    var totalExpense: Double {
        filteredByRange.filter { $0.kind.isExpense }.reduce(0) { $0 + abs($1.amount) }
    }

    func accountName(for transaction: FinanceTransaction) -> String? {
        accountsById[transaction.accountId]?.name
    }

    var currencyCode: String {
        accountsById.values.first?.currency ?? "EUR"
    }
}

extension StartViewState {
    /// groups the records into the buckets of the selected range
    static func makeBuckets(
        from transactions: [FinanceTransaction],
        range: ChartRange,
        calendar: Calendar = .current
    ) -> [FlowBucket] {
        let interval = range.interval()
        let component = range.bucket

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

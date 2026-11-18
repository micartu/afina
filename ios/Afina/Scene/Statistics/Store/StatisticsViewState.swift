//
//  StatisticsViewState.swift
//  Afina
//

import Caching
import Foundation

struct StatisticsViewState {
    static var initial = StatisticsViewState()

    var isLoading = true
    var stats: CacheStatistics = .empty
    var accounts: Int = 0
    var pending: Int = 0
    var isSyncing = false
    var lastSync: Date?
    var user: String?

    var periodText: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        guard let first = stats.firstDate, let last = stats.lastDate else {
            return "no data"
        }
        return formatter.string(from: first) + " – " + formatter.string(from: last)
    }
}

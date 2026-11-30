//
//  StartViewAction.swift
//  Afina
//

import Caching
import Foundation

enum StartViewAction {
    case appeared
    case queryChanged(String)
    case rangeChanged(ChartRange)
    case transactionTapped(FinanceTransaction)
    case createTransactionTapped
    case reload
    /// the filter sheet limited the operations to one account, `nil` is any
    case accountFilterChanged(String?)
    /// the filter sheet limited the operations to one member, `nil` is anyone
    case userFilterChanged(String?)
    /// the filter sheet replaced the period with a custom interval
    case dateFilterChanged(start: Date?, end: Date?)
    /// every filter of the sheet is dropped at once
    case resetFilters
}

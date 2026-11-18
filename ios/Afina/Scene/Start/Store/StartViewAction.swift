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
}

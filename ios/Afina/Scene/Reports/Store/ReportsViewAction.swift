//
//  ReportsViewAction.swift
//  Afina
//

import Foundation

enum ReportsViewAction {
    case appeared
    case reload
    case select(period: ReportPeriod)
    case toggle(grouping: ReportGrouping)
    /// limits the report to one family member, `nil` shows everyone
    case selectUser(String?)
}
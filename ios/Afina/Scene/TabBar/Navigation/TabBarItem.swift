//
//  TabBarItem.swift
//  Afina
//

import Foundation

enum TabBarItem: String, CaseIterable {
    case start
    case accounts
    case statistics

    var title: String {
        switch self {
        case .start: return L10n.t("tab.start")
        case .accounts: return L10n.t("tab.accounts")
        case .statistics: return L10n.t("tab.statistics")
        }
    }

    var image: String {
        switch self {
        case .start: return "house"
        case .accounts: return "creditcard"
        case .statistics: return "chart.bar.xaxis"
        }
    }
}

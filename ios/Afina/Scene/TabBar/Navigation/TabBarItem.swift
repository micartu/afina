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
        case .start: return "Start"
        case .accounts: return "Accounts"
        case .statistics: return "Statistics"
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

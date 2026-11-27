//
//  SettingsViewAction.swift
//  Afina
//

import Foundation

enum SettingsViewAction {
    /// the tab was shown: read the stored preferences
    case appeared
    case syncToggled(Bool)
    case syncNowTapped
    case logoutTapped
}
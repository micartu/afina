//
//  SettingsViewState.swift
//  Afina
//

import Foundation

struct SettingsViewState {
    static var initial = SettingsViewState()

    var isSyncing = false
    var lastSync: Date?
    /// the display name of the signed in user, `nil` before the first lookup
    var user: String?
}
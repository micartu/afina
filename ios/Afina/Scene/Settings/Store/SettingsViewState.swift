//
//  SettingsViewState.swift
//  Afina
//

import Caching
import Foundation

struct SettingsViewState {
    static var initial = SettingsViewState()

    var isSyncing = false
    var lastSync: Date?
    /// the display name of the signed in user, `nil` before the first lookup
    var user: String?
    /// the bank the "import data" section reads a statement of
    var importProvider: ImportProvider = .default
    /// the file picker is being filled
    var isPickingImportFile = false
    /// a statement is being read
    var isReadingImportFile = false
    /// the account an imported statement is written to, `nil` before the first lookup
    var importAccount: FinanceAccount?
    /// a "delete my data" run is in flight
    var isDeletingData = false
}

extension ImportProvider {
    /// the bank the picker offers first
    static var `default`: ImportProvider { allCases.first ?? .sber }
}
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

    /// the bank the "import data" section reads a statement of
    case importProviderChanged(ImportProvider)
    /// "import data" tapped: the file picker is shown
    case importTapped
    /// the picker was dismissed without a file
    case importCancelled
    /// the picker returned a statement file
    case importFilePicked(URL)
}
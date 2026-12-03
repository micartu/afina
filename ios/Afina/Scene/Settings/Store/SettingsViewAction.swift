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

    /// "delete my data" tapped: the user is asked what has to go
    case deleteDataTapped
    /// the user chose to forget the records on this device only
    case deleteLocalConfirmed
    /// the user chose to delete the records on the server as well; this still
    /// needs a second confirmation because it cannot be undone
    case deleteEverythingConfirmed
    /// the second confirmation was accepted
    case deleteEverythingFinalConfirmed
}
//
//  ImportAction.swift
//  Afina
//

import Caching
import Foundation

enum ImportAction {
    /// the review screen was shown: the categories and the remembered assignments are read
    case appeared
    /// the user picked another category for the row with this id
    case categoryChanged(rowId: String, choice: ImportCategoryChoice)
    case confirmTapped
    case cancelTapped
}
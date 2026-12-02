//
//  SettingsCoordinatorRoute.swift
//  Afina
//

import Foundation

enum SettingsCoordinatorRoute: Codable, Hashable, Identifiable {
    var id: String { String(describing: self) }

    case none
    /// the review of a statement the user picked in the "import data" section
    case importReview(ImportReviewContext)
}
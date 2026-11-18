//
//  StartCoordinatorRoute.swift
//  Afina
//

import Foundation

enum StartCoordinatorRoute: Codable, Hashable, Identifiable {
    var id: String { String(describing: self) }

    case editor(TransactionEditorContext)
}

//
//  AccountEditorRoute.swift
//  Afina
//

import Foundation

enum AccountEditorRoute: Codable, Hashable, Identifiable {
    var id: String { String(describing: self) }

    case editor(AccountEditorContext)
}

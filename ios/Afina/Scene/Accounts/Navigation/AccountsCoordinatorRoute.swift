//
//  AccountsCoordinatorRoute.swift
//  Afina
//

import Caching
import Foundation

enum AccountsCoordinatorRoute: Codable, Hashable, Identifiable {
    var id: String { String(describing: self) }

    case transactions(accountId: String, name: String)
    case editor(TransactionEditorContext)
    case accountEditor(AccountEditorContext)
}

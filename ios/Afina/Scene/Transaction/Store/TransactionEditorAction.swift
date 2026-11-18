//
//  TransactionEditorAction.swift
//  Afina
//

import Caching
import Foundation

enum TransactionEditorAction {
    case appeared
    case kindChanged(TransactionKind)
    case amountChanged(String)
    case detailsChanged(String)
    case dateChanged(Date)
    case accountChanged(String)
    case targetAccountChanged(String?)
    case actorChanged(String?)
    case addUserTapped
    case newUserNameChanged(String)
    case confirmAddUser
    case cancelAddUser
    case save
    case delete
    case cancel
}

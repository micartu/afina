//
//  LoginCoordinatorEvent.swift
//  Afina
//

import Foundation

enum LoginCoordinatorEvent {
    case loggedIn
    /// only emitted by the re-login cover when the user postpones signing in
    case cancelled
}

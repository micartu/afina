//
//  LoginViewState.swift
//  Afina
//

import Foundation

struct LoginViewState {
    static var initial = LoginViewState()

    var login = ""
    var password = ""
    var isBusy = false
    var errorMessage: String?

    var canSubmit: Bool {
        !login.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
            && !isBusy
    }
}

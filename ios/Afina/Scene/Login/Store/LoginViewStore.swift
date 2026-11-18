//
//  LoginViewStore.swift
//  Afina
//

import Combine
import AfinaNet
import SwiftUI

final class LoginViewStore: Store, ObservableObject {
    @MainActor @Published var state: LoginViewState = .initial

    private let coordinator: LoginCoordinator
    private let auth: AuthService

    @MainActor
    init(coordinator: LoginCoordinator, auth: AuthService) {
        self.coordinator = coordinator
        self.auth = auth
    }
}

extension LoginViewStore {
    @MainActor func send(_ action: LoginViewAction) {
        switch action {
        case let .loginChanged(value):
            state.login = value
            state.errorMessage = nil

        case let .passwordChanged(value):
            state.password = value
            state.errorMessage = nil

        case .submit:
            guard state.canSubmit else { return }
            state.isBusy = true
            state.errorMessage = nil
            auth.login(login: state.login, password: state.password) { [weak self] result in
                guard let self else { return }
                self.state.isBusy = false
                switch result {
                case .success:
                    self.state.password = ""
                    self.coordinator.didLogin()
                case let .failure(error):
                    self.state.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

//
//  LoginCoordinator.swift
//  Afina
//

import Combine
import AfinaNet
import SwiftUI

final class LoginCoordinator: Coordinator {
    private let eventSubject = PassthroughSubject<LoginCoordinatorEvent, Never>()
    private var cancellables = Set<AnyCancellable>()

    let navigationController = NavigationController()
    private let auth: AuthService

    /// A re-login is presented over the tab bar: the user can postpone it and
    /// keep working with the cached data.
    let isReLogin: Bool

    @ViewBuilder @MainActor var rootView: some View {
        LoginView(
            store: LoginViewStore(coordinator: self, auth: auth),
            onCancel: isReLogin ? { [weak self] in self?.cancelReLogin() } : nil
        )
            .navigationDestination(for: LoginCoordinatorRoute.self, destination: coordinate(_:))
    }

    init(auth: AuthService, isReLogin: Bool = false) {
        self.auth = auth
        self.isReLogin = isReLogin
    }
}

// MARK: - Event Emitter

extension LoginCoordinator: EventEmitting {
    var eventPublisher: AnyPublisher<LoginCoordinatorEvent, Never> {
        eventSubject.eraseToAnyPublisher()
    }
}

// MARK: - Coordinating

extension LoginCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: LoginCoordinatorRoute) -> some View {
        switch route {
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Methods

extension LoginCoordinator {
    func didLogin() {
        eventSubject.send(.loggedIn)
    }

    func cancelReLogin() {
        guard isReLogin else { return }
        eventSubject.send(.cancelled)
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}

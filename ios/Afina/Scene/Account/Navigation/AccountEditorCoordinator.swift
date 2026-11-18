//
//  AccountEditorCoordinator.swift
//  Afina
//

import AfinaNet
import Caching
import SwiftUI

/// Presented as a sheet from the Accounts tab.
final class AccountEditorCoordinator: Coordinator {
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let context: AccountEditorContext

    let navigationController = NavigationController()
    private let onFinish: () -> Void

    @ViewBuilder @MainActor var rootView: some View {
        AccountEditorView(store: AccountEditorStore(
            coordinator: self,
            cache: cache,
            api: api,
            context: context
        ))
        .navigationDestination(for: AccountEditorRoute.self, destination: coordinate(_:))
    }

    init(
        cache: FinanceCache,
        api: FinanceApiService,
        context: AccountEditorContext,
        onFinish: @escaping () -> Void
    ) {
        self.cache = cache
        self.api = api
        self.context = context
        self.onFinish = onFinish
    }
}

// MARK: - Coordinating

extension AccountEditorCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: AccountEditorRoute) -> some View {
        switch route {
        case .editor:
            EmptyView()
        }
    }
}

// MARK: - Methods

extension AccountEditorCoordinator {
    func dismissScreen() {
        didFinish()
    }

    func didFinish() {
        onFinish()
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}

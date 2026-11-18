//
//  TransactionEditorCoordinator.swift
//  Afina
//

import AfinaNet
import Caching
import SwiftUI

/// Presented as a sheet from the Start and the Accounts tabs.
final class TransactionEditorCoordinator: Coordinator {
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let context: TransactionEditorContext

    let navigationController = NavigationController()
    private let onFinish: () -> Void

    @ViewBuilder @MainActor var rootView: some View {
        TransactionEditorView(store: TransactionEditorStore(
            coordinator: self,
            cache: cache,
            api: api,
            context: context
        ))
        .navigationDestination(for: TransactionEditorRoute.self, destination: coordinate(_:))
    }

    init(
        cache: FinanceCache,
        api: FinanceApiService,
        context: TransactionEditorContext,
        onFinish: @escaping () -> Void
    ) {
        self.cache = cache
        self.api = api
        self.context = context
        self.onFinish = onFinish
    }
}

// MARK: - Coordinating

extension TransactionEditorCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: TransactionEditorRoute) -> some View {
        switch route {
        case .editor:
            EmptyView()
        }
    }
}

// MARK: - Methods

extension TransactionEditorCoordinator {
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

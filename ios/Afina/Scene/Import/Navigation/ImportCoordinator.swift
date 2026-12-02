//
//  ImportCoordinator.swift
//  Afina
//
//  Presented as a sheet from the settings tab once a statement was read.
//

import AfinaNet
import Caching
import SwiftUI

final class ImportCoordinator: Coordinator {
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let context: ImportReviewContext

    let navigationController = NavigationController()
    /// told how many operations were written, so the tabs can reload
    private let onFinish: (Int) -> Void

    @ViewBuilder @MainActor var rootView: some View {
        ImportReviewView(store: ImportStore(
            coordinator: self,
            cache: cache,
            api: api,
            statement: context.statement,
            provider: context.provider,
            accountId: context.accountId
        ))
        .navigationDestination(for: ImportCoordinatorRoute.self, destination: coordinate(_:))
    }

    init(
        cache: FinanceCache,
        api: FinanceApiService,
        context: ImportReviewContext,
        onFinish: @escaping (Int) -> Void
    ) {
        self.cache = cache
        self.api = api
        self.context = context
        self.onFinish = onFinish
    }
}

// MARK: - Coordinating

extension ImportCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: ImportCoordinatorRoute) -> some View {
        switch route {
        case .review:
            // the review is the root of the sheet itself
            EmptyView()
        }
    }
}

// MARK: - Methods

extension ImportCoordinator {
    func dismissScreen() {
        onFinish(0)
    }

    func didFinish(imported count: Int) {
        onFinish(count)
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}
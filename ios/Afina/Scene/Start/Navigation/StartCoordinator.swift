//
//  StartCoordinator.swift
//  Afina
//

import AfinaNet
import Caching
import Combine
import SwiftUI

final class StartCoordinator: Coordinator {
    let navigationController = NavigationController()
    private let cache: FinanceCache
    private let api: FinanceApiService
    private var editorCoordinator: TransactionEditorCoordinator?

    /// signals the tab bar that the cached data changed
    let dataChangedSubject = PassthroughSubject<Void, Never>()

    var dataChanged: AnyPublisher<Void, Never> {
        dataChangedSubject.eraseToAnyPublisher()
    }

    private lazy var store = StartViewStore(coordinator: self, cache: cache)

    @ViewBuilder @MainActor var rootView: some View {
        StartView(store: store)
            .navigationDestination(for: StartCoordinatorRoute.self, destination: coordinate(_:))
            .sheetDestination(for: StartCoordinatorRoute.self, sheet: coordinate(_:))
    }

    init(cache: FinanceCache, api: FinanceApiService) {
        self.cache = cache
        self.api = api
    }
}

// MARK: - Coordinating

extension StartCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: StartCoordinatorRoute) -> some View {
        switch route {
        case .editor:
            if let editorCoordinator {
                CoordinatedView(editorCoordinator)
            }
        }
    }
}

// MARK: - Methods

extension StartCoordinator {
    func openEditor(_ context: TransactionEditorContext) {
        let coordinator = TransactionEditorCoordinator(cache: cache, api: api, context: context) { [weak self] in
            self?.navigationController.sheetPath.sheet = nil
            self?.editorCoordinator = nil
            self?.store.send(.reload)
            self?.dataChangedSubject.send(())
        }
        editorCoordinator = coordinator
        navigationController.presentSheet(StartCoordinatorRoute.editor(context))
    }

    func reload() {
        store.send(.reload)
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}

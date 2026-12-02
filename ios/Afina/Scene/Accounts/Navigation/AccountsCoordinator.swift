//
//  AccountsCoordinator.swift
//  Afina
//

import AfinaNet
import Caching
import Combine
import SwiftUI

final class AccountsCoordinator: Coordinator {
    let navigationController = NavigationController()
    private let cache: FinanceCache
    private let api: FinanceApiService
    private var editorCoordinator: TransactionEditorCoordinator?
    private var accountEditorCoordinator: AccountEditorCoordinator?

    let dataChangedSubject = PassthroughSubject<Void, Never>()

    var dataChanged: AnyPublisher<Void, Never> {
        dataChangedSubject.eraseToAnyPublisher()
    }

    private lazy var store = AccountsViewStore(coordinator: self, cache: cache)

    @ViewBuilder @MainActor var rootView: some View {
        AccountsView(store: store)
            .navigationDestination(for: AccountsCoordinatorRoute.self, destination: coordinate(_:))
            .sheetDestination(for: AccountsCoordinatorRoute.self, sheet: coordinate(_:))
    }

    init(cache: FinanceCache, api: FinanceApiService) {
        self.cache = cache
        self.api = api
    }
}

// MARK: - Coordinating

extension AccountsCoordinator {
    @ViewBuilder @MainActor func coordinate(_ route: AccountsCoordinatorRoute) -> some View {
        switch route {
        case let .transactions(accountId, name):
            AccountTransactionsView(store: AccountTransactionsStore(
                coordinator: self,
                cache: cache,
                accountId: accountId,
                accountName: name
            ))
        case .editor:
            if let editorCoordinator {
                CoordinatedView(editorCoordinator)
            }
        case .accountEditor:
            if let accountEditorCoordinator {
                CoordinatedView(accountEditorCoordinator)
            }
        }
    }
}

// MARK: - Methods

extension AccountsCoordinator {
    func openAccount(_ account: FinanceAccount) {
        let route: AccountsCoordinatorRoute = .transactions(accountId: account.id, name: account.name)
        navigationController.push(route)
    }

    func openEditor(_ context: TransactionEditorContext) {
        let coordinator = TransactionEditorCoordinator(cache: cache, api: api, context: context) { [weak self] in
            self?.navigationController.sheetPath.sheet = nil
            self?.editorCoordinator = nil
            self?.reload()
            self?.dataChangedSubject.send(())
        }
        editorCoordinator = coordinator
        navigationController.presentSheet(AccountsCoordinatorRoute.editor(context))
    }

    /// opens the account dialog; `account == nil` adds a new one
    func openAccountEditor(_ account: FinanceAccount?) {
        let context = AccountEditorContext(account: account, fallbackFamilyId: store.state.familyId)
        let coordinator = AccountEditorCoordinator(
            cache: cache,
            api: api,
            context: context
        ) { [weak self] in
            self?.navigationController.sheetPath.sheet = nil
            self?.accountEditorCoordinator = nil
            self?.reload()
            self?.dataChangedSubject.send(())
        }
        accountEditorCoordinator = coordinator
        navigationController.presentSheet(AccountsCoordinatorRoute.accountEditor(context))
    }

    func reload() {
        store.send(.reload)
    }

    func presentAlert<T>(_ alert: T) where T: AlertDisplayable {
        navigationController.presentAlert(alert)
    }
}

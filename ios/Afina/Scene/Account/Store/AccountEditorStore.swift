//
//  AccountEditorStore.swift
//  Afina
//

import AfinaNet
import Caching
import Combine
import SwiftUI

final class AccountEditorStore: Store, ObservableObject {
    @MainActor @Published var state = AccountEditorState()

    private let coordinator: AccountEditorCoordinator
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let context: AccountEditorContext

    @MainActor
    init(
        coordinator: AccountEditorCoordinator,
        cache: FinanceCache,
        api: FinanceApiService,
        context: AccountEditorContext
    ) {
        self.coordinator = coordinator
        self.cache = cache
        self.api = api
        self.context = context

        if let account = context.account {
            state.accountId = account.id
            state.isNew = false
            state.familyId = account.familyId
            state.name = account.name
            state.kind = account.kind
            state.currency = account.currency
            state.initialBalanceText = Self.format(account.initialBalance)
            state.creditLimitText = account.creditLimit.map(Self.format) ?? ""
        }
        // a new account joins the family of the accounts already cached
        state.familyId = state.familyId.isEmpty ? context.fallbackFamilyId : state.familyId
    }
}

// MARK: - Actions

extension AccountEditorStore {
    @MainActor func send(_ action: AccountEditorAction) {
        switch action {
        case .appeared:
            loadFamilyIfNeeded()
            loadTransactionsTotal()

        case let .nameChanged(name):
            state.name = name

        case let .kindChanged(kind):
            state.kind = kind

        case let .currencyChanged(currency):
            state.currency = currency

        case let .initialBalanceChanged(text):
            state.initialBalanceText = text

        case let .creditLimitChanged(text):
            state.creditLimitText = text

        case .save:
            save()

        case .delete:
            delete()

        case .cancel:
            coordinator.dismissScreen()
        }
    }
}

// MARK: - Private

private extension AccountEditorStore {
    /// a new account has to belong to the family the other accounts are in
    @MainActor func loadFamilyIfNeeded() {
        guard state.familyId.isEmpty else { return }
        Task { [cache, weak self] in
            let accounts = await cache.loadAccounts()
            guard let self, self.state.familyId.isEmpty else { return }
            self.state.familyId = accounts.first?.familyId ?? ""
        }
    }

    /// the credit card preview needs the sum of the operations of the account
    @MainActor func loadTransactionsTotal() {
        guard !state.isNew else { return }
        Task { [cache, weak self, accountId = state.accountId] in
            let transactions = await cache.loadTransactions(accountId: accountId)
            guard let self else { return }
            self.state.transactionsTotal = transactions.reduce(0) { $0 + $1.amount }
        }
    }

    @MainActor func save() {
        guard state.canSave else { return }
        // the API service reads the family as a Guid, so an account created
        // before any family is known can only be kept locally
        let hasFamily = UUID(uuidString: state.familyId) != nil
        state.isSaving = true

        let account = FinanceAccount(
            id: state.accountId,
            familyId: state.familyId,
            name: state.name.trimmingCharacters(in: .whitespaces),
            kind: state.kind,
            currency: state.currency,
            initialBalance: state.initialBalance ?? 0,
            creditLimit: state.kind.isCreditCard ? state.creditLimit : nil
        )
        let isNew = state.isNew
        let dto = AccountDto(
            id: account.id,
            familyId: account.familyId,
            name: account.name,
            type: ApiAccountType(kindName: account.kind.rawValue) ?? .checking,
            currency: account.currency,
            initialBalance: account.initialBalance,
            creditLimit: account.creditLimit
        )

        Task { [api, cache, weak self] in
            // the cache is written first so the account shows up immediately,
            // even when the API service is unreachable
            await cache.save(account: account)

            guard hasFamily else {
                guard let self else { return }
                self.state.isSaving = false
                self.coordinator.didFinish()
                self.coordinator.presentAlert(
                    CustomAlert(
                        title: L10n.t("accounts.savedLocallyTitle"),
                        message: L10n.t("accounts.noFamilyMessage"),
                        buttons: [.cancelButton(title: L10n.t("common.ok"))]
                    )
                )
                return
            }

            do {
                let saved: AccountDto = try await withCheckedThrowingContinuation { continuation in
                    if isNew {
                        api.createAccount(dto) { continuation.resume(with: $0) }
                    } else {
                        api.updateAccount(dto) { continuation.resume(with: $0) }
                    }
                }
                await cache.save(account: FinanceAccount(
                    id: saved.id,
                    familyId: saved.familyId,
                    name: saved.name,
                    kind: AccountKind(apiValue: saved.type.kindName),
                    currency: saved.currency,
                    initialBalance: saved.initialBalance,
                    creditLimit: saved.creditLimit
                ))
                guard let self else { return }
                self.state.isSaving = false
                self.coordinator.didFinish()
            } catch {
                guard let self else { return }
                self.state.isSaving = false
                self.coordinator.didFinish()
                self.coordinator.presentAlert(
                    CustomAlert(
                        title: L10n.t("accounts.savedLocallyTitle"),
                        message: L10n.t("accounts.savedLocallyMessage")
                            + error.localizedDescription,
                        buttons: [.cancelButton(title: L10n.t("common.ok"))]
                    )
                )
            }
        }
    }

    @MainActor func delete() {
        guard !state.isNew else {
            coordinator.dismissScreen()
            return
        }
        coordinator.presentAlert(
            CustomAlert(
                title: L10n.t("accounts.deleteConfirmTitle"),
                message: L10n.t("accounts.deleteConfirmMessage"),
                buttons: [
                    .destructiveButton(title: L10n.t("common.delete")) { [weak self] in
                        self?.performDelete()
                    },
                    .cancelButton(title: L10n.t("common.cancel"))
                ]
            )
        )
    }

    @MainActor func performDelete() {
        let id = state.accountId
        Task { [cache, weak self] in
            await cache.deleteAccount(id: id)
            guard let self else { return }
            self.coordinator.didFinish()
        }
    }

    static func format(_ amount: Double) -> String {
        if amount == amount.rounded() {
            return String(format: "%.0f", amount)
        }
        return String(format: "%.2f", amount)
    }
}
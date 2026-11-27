//
//  TransactionEditorStore.swift
//  Afina
//

import AfinaNet
import Caching
import Combine
import SwiftUI

final class TransactionEditorStore: Store, ObservableObject {
    @MainActor @Published var state = TransactionEditorState()

    private let coordinator: TransactionEditorCoordinator
    private let cache: FinanceCache
    private let api: FinanceApiService
    private let context: TransactionEditorContext

    @MainActor
    init(
        coordinator: TransactionEditorCoordinator,
        cache: FinanceCache,
        api: FinanceApiService,
        context: TransactionEditorContext
    ) {
        self.coordinator = coordinator
        self.cache = cache
        self.api = api
        self.context = context

        state.transactionId = context.transaction?.id ?? UUID().uuidString
        state.isNew = context.transaction == nil
        state.accountId = context.preselectedAccountId
        if let transaction = context.transaction {
            state.kind = transaction.kind
            state.amountText = Self.format(transaction.amount)
            state.details = transaction.details
            state.date = transaction.date
            state.targetAccountId = transaction.targetAccountId
            state.actorUserId = transaction.actorUserId
        }
    }
}

// MARK: - Actions

extension TransactionEditorStore {
    @MainActor func send(_ action: TransactionEditorAction) {
        switch action {
        case .appeared:
            loadAccounts()
            loadUsers()

        case let .kindChanged(kind):
            state.kind = kind
            if kind == .transfer, state.targetAccountId == nil {
                state.targetAccountId = state.accounts.first { $0.id != state.accountId }?.id
            }

        case let .amountChanged(text):
            state.amountText = text

        case let .detailsChanged(text):
            state.details = text

        case let .dateChanged(date):
            state.date = date

        case let .accountChanged(id):
            state.accountId = id
            if state.targetAccountId == id {
                state.targetAccountId = nil
            }

        case let .targetAccountChanged(id):
            state.targetAccountId = id

        case let .actorChanged(id):
            state.actorUserId = id

        case .addUserTapped:
            state.isAddingUser = true
            state.newUserName = ""

        case let .newUserNameChanged(name):
            state.newUserName = name

        case .cancelAddUser:
            state.isAddingUser = false
            state.newUserName = ""

        case .confirmAddUser:
            addUser()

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

private extension TransactionEditorStore {
    @MainActor func loadAccounts() {
        Task { [cache, weak self] in
            let accounts = await cache.loadAccounts()
            guard let self else { return }
            self.state.accounts = accounts
            if self.state.accountId.isEmpty {
                self.state.accountId = accounts.first?.id ?? ""
            }
        }
    }

    @MainActor func loadUsers() {
        Task { [cache, weak self] in
            let users = await cache.loadUsers()
            guard let self else { return }
            self.state.users = users
            // fall back to the first member so a new operation is attributed by default
            if self.state.actorUserId == nil {
                self.state.actorUserId = users.first?.id
            }
        }
    }

    /// Adds a family member who is not in the API service yet. The record is written
    /// straight away (the API service assigns the id) and cached so it shows up later.
    @MainActor func addUser() {
        guard state.canAddUser else { return }
        let name = state.newUserName.trimmingCharacters(in: .whitespaces)
        let dto = UserDto(id: UUID().uuidString, familyId: "", email: "", displayName: name)

        Task { [api, cache, weak self] in
            do {
                let created = try await withCheckedThrowingContinuation { continuation in
                    api.createUser(dto) { continuation.resume(with: $0) }
                }
                let member = FinanceUser(
                    id: created.id,
                    familyId: created.familyId,
                    email: created.email,
                    displayName: created.displayName
                )
                await cache.save(user: member)
                guard let self else { return }
                self.state.users.append(member)
                self.state.users.sort { $0.displayName < $1.displayName }
                self.state.actorUserId = member.id
                self.state.isAddingUser = false
                self.state.newUserName = ""
            } catch {
                guard let self else { return }
                self.coordinator.presentAlert(
                    CustomAlert(
                        title: L10n.t("operation.addMemberFailedTitle"),
                        message: error.localizedDescription,
                        buttons: [.cancelButton(title: L10n.t("common.ok"))]
                    )
                )
            }
        }
    }

    @MainActor func save() {
        guard state.canSave else { return }
        state.isSaving = true

        let transaction = FinanceTransaction(
            id: state.transactionId,
            accountId: state.accountId,
            categoryId: context.transaction?.categoryId,
            actorUserId: state.actorUserId,
            amount: state.signedAmount,
            date: state.date,
            details: state.details,
            kind: state.kind,
            targetAccountId: state.kind == .transfer ? state.targetAccountId : nil,
            isDirty: true
        )

        Task { [cache, weak self] in
            await cache.save(transaction)
            guard let self else { return }
            self.state.isSaving = false
            self.coordinator.didFinish()
        }
    }

    @MainActor func delete() {
        guard !state.isNew else {
            coordinator.dismissScreen()
            return
        }
        coordinator.presentAlert(
            CustomAlert(
                title: L10n.t("operation.deleteConfirmTitle"),
                message: L10n.t("operation.deleteConfirmMessage"),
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
        let id = state.transactionId
        Task { [cache, weak self] in
            await cache.delete(id: id)
            guard let self else { return }
            self.coordinator.didFinish()
        }
    }

    static func format(_ amount: Double) -> String {
        let value = abs(amount)
        if value == value.rounded() {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }
}

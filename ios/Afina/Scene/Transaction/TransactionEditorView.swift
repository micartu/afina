//
//  TransactionEditorView.swift
//  Afina
//

import Caching
import SwiftUI

struct TransactionEditorView: View {
    @ObservedObject var store: TransactionEditorStore

    var body: some View {
        Form {
            Section {
                Picker("operation.type", selection: Binding(
                    get: { store.state.kind },
                    set: { store.send(.kindChanged($0)) }
                )) {
                    ForEach(TransactionKind.allCases, id: \.self) { kind in
                        Text(kind.localizedTitle).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("editor.kind")

                HStack {
                    Text(store.state.signedAmount < 0 ? "−" : "+")
                        .font(.title2.monospacedDigit())
                        .foregroundStyle(store.state.kind == .expense ? .red : .green)
                    TextField("0", text: Binding(
                        get: { store.state.amountText },
                        set: { store.send(.amountChanged($0)) }
                    ))
#if os(iOS) || os(xrOS)
                    .keyboardType(.decimalPad)
#endif
                    .font(.title2.monospacedDigit())
                    .accessibilityIdentifier("editor.amount")
                }

                TextField("operation.description", text: Binding(
                    get: { store.state.details },
                    set: { store.send(.detailsChanged($0)) }
                ))
                .accessibilityIdentifier("editor.details")

                DatePicker("common.date", selection: Binding(
                    get: { store.state.date },
                    set: { store.send(.dateChanged($0)) }
                ), displayedComponents: .date)
                .accessibilityIdentifier("editor.date")

                DatePicker("common.time", selection: Binding(
                    get: { store.state.date },
                    set: { store.send(.dateChanged($0)) }
                ), displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("editor.time")
            }

            Section("operation.account") {
                Picker("operation.account", selection: Binding(
                    get: { store.state.accountId },
                    set: { store.send(.accountChanged($0)) }
                )) {
                    ForEach(store.state.accounts) { account in
                        Text(account.name).tag(account.id)
                    }
                }
                .accessibilityIdentifier("editor.account")

                if store.state.kind == .transfer {
                    Picker("operation.targetAccount", selection: Binding(
                        get: { store.state.targetAccountId ?? "" },
                        set: { store.send(.targetAccountChanged($0.isEmpty ? nil : $0)) }
                    )) {
                        Text("operation.notSelected").tag("")
                        ForEach(store.state.accounts.filter { $0.id != store.state.accountId }) { account in
                            Text(account.name).tag(account.id)
                        }
                    }
                    .accessibilityIdentifier("editor.targetAccount")
                }
            }

            if store.state.kind != .transfer {
                Section("operation.whoPaid") {
                    if let actor = store.state.actor {
                        // the member is shown with a cross on the right that detaches them
                        HStack(spacing: 12) {
                            AvatarBadge(initials: actor.initials)
                            Text(actor.displayName)
                                .accessibilityIdentifier("editor.actor.name")
                            Spacer()
                            Button {
                                store.send(.actorChanged(nil))
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("operation.detachFamilyMember")
                            .accessibilityIdentifier("editor.actor.clear")
                        }
                    } else {
                        Text("operation.nobodyAssigned")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("editor.actor.empty")
                    }

                    if store.state.isAddingUser {
                        HStack {
                            TextField("common.name", text: Binding(
                                get: { store.state.newUserName },
                                set: { store.send(.newUserNameChanged($0)) }
                            ))
                            .accessibilityIdentifier("editor.actor.newName")
                            Button("common.add") { store.send(.confirmAddUser) }
                                .disabled(!store.state.canAddUser)
                                .accessibilityIdentifier("editor.actor.confirmAdd")
                            Button("common.cancel") { store.send(.cancelAddUser) }
                                .accessibilityIdentifier("editor.actor.cancelAdd")
                        }
                    } else {
                        Picker("operation.familyMember", selection: Binding(
                            get: { store.state.actorUserId ?? "" },
                            set: { store.send(.actorChanged($0.isEmpty ? nil : $0)) }
                        )) {
                            Text("operation.nobody").tag("")
                            ForEach(store.state.users) { user in
                                Text(user.displayName).tag(user.id)
                            }
                        }
                        .accessibilityIdentifier("editor.actor")

                        Button {
                            store.send(.addUserTapped)
                        } label: {
                            Label("operation.newFamilyMember", systemImage: "person.badge.plus")
                        }
                        .accessibilityIdentifier("editor.actor.add")
                    }
                }
            }

            if !store.state.isNew {
                Section {
                    Button(role: .destructive) {
                        store.send(.delete)
                    } label: {
                        Label("operation.delete", systemImage: "trash")
                    }
                    .accessibilityIdentifier("editor.delete")
                }
            }
        }
        .navigationTitle(store.state.isNew ? L10n.t("start.newOperation") : L10n.t("operation.edit"))
#if os(iOS) || os(xrOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { store.send(.cancel) }
                    .accessibilityIdentifier("editor.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(store.state.isSaving ? L10n.t("common.saving") : L10n.t("common.save")) { store.send(.save) }
                    .disabled(!store.state.canSave)
                    .accessibilityIdentifier("editor.save")
            }
        }
        .onAppear { store.send(.appeared) }
    }
}

/// small round badge with the initials of a family member
private struct AvatarBadge: View {
    let initials: String

    var body: some View {
        Text(initials)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(Circle().fill(Color.accentColor))
    }
}

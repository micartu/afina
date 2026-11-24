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
                Picker("Type", selection: Binding(
                    get: { store.state.kind },
                    set: { store.send(.kindChanged($0)) }
                )) {
                    ForEach(TransactionKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(kind)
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

                TextField("Description", text: Binding(
                    get: { store.state.details },
                    set: { store.send(.detailsChanged($0)) }
                ))
                .accessibilityIdentifier("editor.details")

                DatePicker("Date", selection: Binding(
                    get: { store.state.date },
                    set: { store.send(.dateChanged($0)) }
                ), displayedComponents: .date)
                .accessibilityIdentifier("editor.date")

                DatePicker("Time", selection: Binding(
                    get: { store.state.date },
                    set: { store.send(.dateChanged($0)) }
                ), displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("editor.time")
            }

            Section("Account") {
                Picker("Account", selection: Binding(
                    get: { store.state.accountId },
                    set: { store.send(.accountChanged($0)) }
                )) {
                    ForEach(store.state.accounts) { account in
                        Text(account.name).tag(account.id)
                    }
                }
                .accessibilityIdentifier("editor.account")

                if store.state.kind == .transfer {
                    Picker("To account", selection: Binding(
                        get: { store.state.targetAccountId ?? "" },
                        set: { store.send(.targetAccountChanged($0.isEmpty ? nil : $0)) }
                    )) {
                        Text("Not selected").tag("")
                        ForEach(store.state.accounts.filter { $0.id != store.state.accountId }) { account in
                            Text(account.name).tag(account.id)
                        }
                    }
                    .accessibilityIdentifier("editor.targetAccount")
                }
            }

            Section("Who paid") {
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
                        .accessibilityLabel("Detach family member")
                        .accessibilityIdentifier("editor.actor.clear")
                    }
                } else {
                    Text("Nobody assigned")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("editor.actor.empty")
                }

                if store.state.isAddingUser {
                    HStack {
                        TextField("Name", text: Binding(
                            get: { store.state.newUserName },
                            set: { store.send(.newUserNameChanged($0)) }
                        ))
                        .accessibilityIdentifier("editor.actor.newName")
                        Button("Add") { store.send(.confirmAddUser) }
                            .disabled(!store.state.canAddUser)
                            .accessibilityIdentifier("editor.actor.confirmAdd")
                        Button("Cancel") { store.send(.cancelAddUser) }
                            .accessibilityIdentifier("editor.actor.cancelAdd")
                    }
                } else {
                    Picker("Family member", selection: Binding(
                        get: { store.state.actorUserId ?? "" },
                        set: { store.send(.actorChanged($0.isEmpty ? nil : $0)) }
                    )) {
                        Text("Nobody").tag("")
                        ForEach(store.state.users) { user in
                            Text(user.displayName).tag(user.id)
                        }
                    }
                    .accessibilityIdentifier("editor.actor")

                    Button {
                        store.send(.addUserTapped)
                    } label: {
                        Label("New family member", systemImage: "person.badge.plus")
                    }
                    .accessibilityIdentifier("editor.actor.add")
                }
            }

            if !store.state.isNew {
                Section {
                    Button(role: .destructive) {
                        store.send(.delete)
                    } label: {
                        Label("Delete operation", systemImage: "trash")
                    }
                    .accessibilityIdentifier("editor.delete")
                }
            }
        }
        .navigationTitle(store.state.isNew ? "New operation" : "Edit operation")
#if os(iOS) || os(xrOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { store.send(.cancel) }
                    .accessibilityIdentifier("editor.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(store.state.isSaving ? "Saving…" : "Save") { store.send(.save) }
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

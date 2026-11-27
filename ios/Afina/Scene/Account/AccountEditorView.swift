//
//  AccountEditorView.swift
//  Afina
//

import Caching
import SwiftUI

/// Adds a new account or changes an existing one (name, kind, currency, opening balance).
struct AccountEditorView: View {
    @ObservedObject var store: AccountEditorStore

    var body: some View {
        Form {
            Section {
                TextField("common.name", text: Binding(
                    get: { store.state.name },
                    set: { store.send(.nameChanged($0)) }
                ))
                .accessibilityIdentifier("account.editor.name")

                Picker("operation.type", selection: Binding(
                    get: { store.state.kind },
                    set: { store.send(.kindChanged($0)) }
                )) {
                    ForEach(AccountKind.allCases, id: \.self) { kind in
                        Label(kind.localizedTitle, systemImage: kind.image).tag(kind)
                    }
                }
                .accessibilityIdentifier("account.editor.kind")
            }

            Section("accounts.currency") {
                // the code is what the API service stores, so it is shown next to the name
                Picker("accounts.currency", selection: Binding(
                    get: { store.state.currency },
                    set: { store.send(.currencyChanged($0)) }
                )) {
                    ForEach(Self.currencies, id: \.self) { code in
                        Text("\(Self.label(for: code)) (\(code))").tag(code)
                    }
                }
                .accessibilityIdentifier("account.editor.currency")

                TextField("accounts.openingBalance", text: Binding(
                    get: { store.state.initialBalanceText },
                    set: { store.send(.initialBalanceChanged($0)) }
                ))
#if os(iOS) || os(xrOS)
                .keyboardType(.numbersAndPunctuation)
#endif
                .accessibilityIdentifier("account.editor.balance")
            }

            if !store.state.isNew {
                Section {
                    Button(role: .destructive) {
                        store.send(.delete)
                    } label: {
                        Label("accounts.delete", systemImage: "trash")
                    }
                    .accessibilityIdentifier("account.editor.delete")
                }
            }
        }
        .navigationTitle(store.state.isNew ? L10n.t("accounts.new") : L10n.t("accounts.edit"))
#if os(iOS) || os(xrOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { store.send(.cancel) }
                    .accessibilityIdentifier("account.editor.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(store.state.isSaving ? L10n.t("common.saving") : L10n.t("common.save")) { store.send(.save) }
                    .disabled(!store.state.canSave)
                    .accessibilityIdentifier("account.editor.save")
            }
        }
        .onAppear { store.send(.appeared) }
    }

    /// currencies include the code in the label, so a stale code still reads sensibly
    private static var currencies: [String] {
        AccountEditorState.currencies
    }

    private static func label(for code: String) -> String {
        Locale.current.localizedString(forCurrencyCode: code) ?? code
    }
}

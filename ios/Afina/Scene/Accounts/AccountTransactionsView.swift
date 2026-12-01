//
//  AccountTransactionsView.swift
//  Afina
//

import Caching
import SwiftUI

struct AccountTransactionsView: View {
    @ObservedObject var store: AccountTransactionsStore

    private var currency: String {
        store.state.account?.currency ?? "EUR"
    }

    var body: some View {
        Group {
            if store.state.isLoading {
                ProgressView()
            } else if store.state.transactions.isEmpty {
                ContentUnavailableView(
                    L10n.t("account.noOperations"),
                    systemImage: "list.bullet",
                    description: Text("account.noOperationsDescription")
                )
            } else {
                List {
                    Section {
                        HStack {
                            Text("accounts.balance")
                            Spacer()
                            Text("\(TransactionRowView.format(store.state.balance)) \(currency)")
                                .monospacedDigit()
                                .foregroundStyle(store.state.balance < 0 ? .red : .primary)
                        }
                        .font(.footnote.weight(.semibold))
                    }

                    // a credit card also has to say what is left of its limit, so the
                    // section is there even before the first operation was recorded
                    if let position = store.state.creditPosition {
                        Section("accounts.creditCard") {
                            CreditCardPositionView(
                                position: position,
                                currencyCode: currency
                            )
                            .accessibilityIdentifier("account.credit")
                        }
                    }

                    Section("start.operations") {
                        if store.state.transactions.isEmpty {
                            Text("account.noOperationsInAccount")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("account.noOperations")
                        }
                        ForEach(store.state.transactions) { transaction in
                            Button {
                                store.send(.transactionTapped(transaction))
                            } label: {
                                TransactionRowView(
                                    transaction: transaction,
                                    accountName: nil,
                                    currencyCode: currency
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("account.transaction.\(transaction.id)")
                        }
                    }
                }
                .listStyle(.plain)
                .refreshable { store.send(.reload) }
            }
        }
        .navigationTitle(store.state.account?.name ?? L10n.t("account.title"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("accounts.edit") { store.send(.editAccountTapped) }
                    .accessibilityIdentifier("account.edit")
            }
            let trailingButton = Button {
                store.send(.createTransactionTapped)
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityIdentifier("account.add")
#if os(iOS) || os(xrOS)
            ToolbarItem(
                placement: .topBarTrailing
            ) {
                trailingButton
            }
#else
            ToolbarItem() {
                trailingButton
            }
#endif
        }
        .onAppear { store.send(.appeared) }
    }
}

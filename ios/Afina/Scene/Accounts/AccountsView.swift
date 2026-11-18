//
//  AccountsView.swift
//  Afina
//

import Caching
import SwiftUI

struct AccountsView: View {
    @ObservedObject var store: AccountsViewStore

    var body: some View {
        Group {
            if store.state.isLoading {
                ProgressView()
            } else if store.state.isEmpty {
                ContentUnavailableView(
                    "No accounts",
                    systemImage: "creditcard",
                    description: Text("Accounts appear here after the first sync with the cloud.")
                )
            } else {
                List(store.state.summaries) { summary in
                    Button {
                        store.send(.accountTapped(summary.account))
                    } label: {
                        row(summary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("accounts.account.\(summary.account.id)")
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            store.send(.editAccountTapped(summary.account))
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.accentColor)
                    }
                }
                .listStyle(.plain)
                .refreshable { store.send(.reload) }
            }
        }
        .navigationTitle("Accounts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.send(.addAccountTapped)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New account")
                .accessibilityIdentifier("accounts.add")
            }
        }
        .onAppear { store.send(.appeared) }
    }

    @ViewBuilder private func row(_ summary: AccountSummary) -> some View {
        HStack(spacing: 12) {
            Image(systemName: summary.account.kind.image)
                .frame(width: 34, height: 34)
                .background(Color.secondary.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(summary.account.name)
                    .font(.body.weight(.medium))
                Text("\(summary.account.kind.title) · \(summary.transactionsCount) operations")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text("\(TransactionRowView.format(summary.balance)) \(summary.account.currency)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(summary.balance < 0 ? .red : .primary)
        }
        .contentShape(Rectangle())
    }
}

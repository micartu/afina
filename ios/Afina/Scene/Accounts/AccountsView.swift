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
                    L10n.t("accounts.emptyTitle"),
                    systemImage: "creditcard",
                    description: Text("accounts.emptyDescription")
                )
            } else {
                List {
                    Section {
                        Toggle(isOn: showEmptyAccountsBinding) {
                            L10n.text("accounts.showEmpty")
                        }
                        .accessibilityIdentifier("accounts.showEmptyToggle")
                    }

                    Section {
                        if store.state.hasNoAccountsWithBalance {
                            emptyBalanceHint
                        } else {
                            ForEach(store.state.visibleSummaries) { summary in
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
                                        Label("common.edit", systemImage: "pencil")
                                    }
                                    .tint(.accentColor)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .refreshable { store.send(.reload) }
            }
        }
        .navigationTitle(L10n.t("tab.accounts"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.send(.addAccountTapped)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("accounts.new")
                .accessibilityIdentifier("accounts.add")
            }
        }
        .onAppear { store.send(.appeared) }
    }

    private var showEmptyAccountsBinding: Binding<Bool> {
        Binding(
            get: { store.state.showEmptyAccounts },
            set: { store.send(.showEmptyAccountsToggled($0)) }
        )
    }

    /// shown when every account has a zero balance, so the toggled-on list would
    /// be empty all the same
    private var emptyBalanceHint: some View {
        VStack(alignment: .leading, spacing: 4) {
            L10n.text("accounts.emptyBalanceTitle")
                .font(.body.weight(.medium))
            L10n.text("accounts.emptyBalanceDescription")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityIdentifier("accounts.emptyBalance")
    }

    @ViewBuilder private func row(_ summary: AccountSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: summary.account.kind.image)
                    .frame(width: 34, height: 34)
                    .background(Color.secondary.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.account.name)
                        .font(.body.weight(.medium))
                    Text(verbatim: "\(summary.account.kind.localizedTitle) · "
                        + L10n.t("accounts.operationsCount", count: summary.transactionsCount))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Text("\(TransactionRowView.format(summary.balance)) \(summary.account.currency)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(summary.balance < 0 ? .red : .primary)
            }

            // a credit card also has to say what is left of its limit
            if let position = summary.creditPosition {
                CreditCardPositionView(
                    position: position,
                    currencyCode: summary.account.currency,
                    compact: true
                )
                .accessibilityIdentifier("accounts.credit.\(summary.account.id)")
            }
        }
        .contentShape(Rectangle())
    }
}

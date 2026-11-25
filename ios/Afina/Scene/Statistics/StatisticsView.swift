//
//  StatisticsView.swift
//  Afina
//

import Caching
import SwiftUI

struct StatisticsView: View {
    @ObservedObject var store: StatisticsViewStore

    var body: some View {
        Form {
            Section("Usage") {
                row(title: "Operations", value: "\(store.state.stats.totalTransactions)")
                row(title: "Income records", value: "\(store.state.stats.incomeTransactions)")
                row(
                    title: "Income Sum",
                    value: format(store.state.stats.totalIncome)
                )
                row(title: "Expense records", value: "\(store.state.stats.expenseTransactions)")
                row(
                    title: "Expense Sum",
                    value: format(store.state.stats.totalExpense)
                )
                row(title: "Transfers", value: "\(store.state.stats.transferTransactions)")
                row(title: "Accounts", value: "\(store.state.stats.accounts)")
                row(title: "Period", value: store.state.periodText)
                row(
                    title: "Total Sum",
                    value: format(
                        store.state.stats.totalNetSum
                    )
                )
            }

            Section("Local cache") {
                row(title: "Waiting for sync", value: "\(store.state.stats.pending)")
                row(
                    title: "Last sync",
                    value: store.state.lastSync.map {
                        $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? "never"
                )
                if let user = store.state.user {
                    row(title: "Signed in as", value: user)
                }
            }

            Section {
                Toggle("Sync with the cloud", isOn: Binding(
                    get: { store.syncEnabled },
                    set: { store.send(.syncToggled($0)) }
                ))
                .accessibilityIdentifier("statistics.syncToggle")

                Button {
                    store.send(.syncNowTapped)
                } label: {
                    HStack {
                        if store.state.isSyncing {
                            ProgressView()
                        }
                        Text(store.state.isSyncing ? "Syncing…" : "Sync now")
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(store.state.isSyncing)
                .accessibilityIdentifier("statistics.syncNow")
            } footer: {
                Text("The app works offline from the local database. Changes are sent to the API service only when you ask for it here.")
            }

            Section {
                Button("Sign out", role: .destructive) {
                    store.send(.logoutTapped)
                }
                .accessibilityIdentifier("statistics.logout")
            }
        }
        .onAppear { store.send(.appeared) }
        .refreshable { store.send(.reload) }
        .navigationTitle("Statistics")
    }

    @ViewBuilder private func row(title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
    
    func format(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = (value == value.rounded()) ? 0 : 2
        formatter.groupingSeparator = " "
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

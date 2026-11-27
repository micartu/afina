//
//  StatisticsView.swift
//  Afina
//

import Caching
import SwiftUI

struct StatisticsView: View {
    @ObservedObject var store: StatisticsViewStore
    @ObservedObject var language: LanguagePreferences

    var body: some View {
#if os(macOS)
        // macOS has no grouped Form: the tab draws its own cards instead.
        StatisticsMacLayout(store: store, language: language)
#else
        Form {
            Section("statistics.usage") {
                row(title: "start.operations", value: "\(store.state.stats.totalTransactions)")
                row(title: "statistics.incomeRecords", value: "\(store.state.stats.incomeTransactions)")
                row(title: "statistics.expenseRecords", value: "\(store.state.stats.expenseTransactions)")
                row(title: "statistics.transfers", value: "\(store.state.stats.transferTransactions)")
                row(title: "tab.accounts", value: "\(store.state.stats.accounts)")
                row(title: "statistics.period", value: store.state.periodText)
                row(
                    title: "statistics.incomeSum",
                    value: format(store.state.stats.totalIncome)
                )
                row(
                    title: "statistics.expenseSum",
                    value: format(store.state.stats.totalExpense)
                )
                row(
                    title: "statistics.totalSum",
                    value: format(
                        store.state.stats.totalNetSum
                    )
                )
            }

            Section("statistics.localCache") {
                row(title: "statistics.waitingForSync", value: "\(store.state.stats.pending)")
                row(
                    title: "statistics.lastSync",
                    value: store.state.lastSync.map {
                        $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? L10n.t("common.never")
                )
                if let user = store.state.user {
                    row(title: "statistics.signedInAs", value: user)
                }
            }

            Section {
                Toggle("statistics.syncWithCloud", isOn: Binding(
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
                        Text(store.state.isSyncing ? L10n.t("statistics.syncing") : L10n.t("statistics.syncNow"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(store.state.isSyncing)
                .accessibilityIdentifier("statistics.syncNow")
            } footer: {
                Text("statistics.syncHint")
            }

            Section("statistics.language") {
                LanguagePicker(selected: language.languageIdentifier) { language.select($0) }
            }

            Section {
                Button("statistics.signOut", role: .destructive) {
                    store.send(.logoutTapped)
                }
                .accessibilityIdentifier("statistics.logout")
            }
        }
        .onAppear { store.send(.appeared) }
        .refreshable { store.send(.reload) }
        .navigationTitle(L10n.t("tab.statistics"))
#endif
    }

#if !os(macOS)
    @ViewBuilder private func row(title: LocalizedStringKey, value: String) -> some View {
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
        StatisticsFormat.amount(value)
    }
#endif
}

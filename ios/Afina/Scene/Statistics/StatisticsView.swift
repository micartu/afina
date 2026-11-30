//
//  StatisticsView.swift
//  Afina
//

import Caching
import SwiftUI

struct StatisticsView: View {
    @ObservedObject var store: StatisticsViewStore

    var body: some View {
#if os(macOS)
        // macOS has no grouped Form: the tab draws its own cards instead.
        StatisticsMacLayout(store: store)
#else
        Form {
            Section {
                NavigationLink(value: StatisticsCoordinatorRoute.reports) {
                    Label("reports.open", systemImage: "chart.bar.doc.horizontal")
                        .font(.body)
                }
                .accessibilityIdentifier("statistics.reports")
            }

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

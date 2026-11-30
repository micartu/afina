//
//  StatisticsMacLayout.swift
//  Afina
//

#if os(macOS)

import AppKit
import Caching
import SwiftUI

/// macOS presentation of the statistics tab.
///
/// The system `Form` on macOS renders a plain column list: the values are glued
/// to the window edges and the sections are not separated visually. The same
/// content is drawn here as inset cards with tinted section headers, so the tab
/// keeps the grouped look the app has on iOS.
struct StatisticsMacLayout: View {
    @ObservedObject var store: StatisticsViewStore

    private let cardBackground = Color(nsColor: .controlBackgroundColor)
    private let windowBackground = Color(nsColor: .windowBackgroundColor)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                reportsSection
                usageSection
                cacheSection
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(windowBackground)
        .navigationTitle(L10n.t("tab.statistics"))
        .onAppear { store.send(.appeared) }
    }
}

// MARK: - Sections

private extension StatisticsMacLayout {
    @ViewBuilder var reportsSection: some View {
        card("reports.title", systemImage: "chart.bar.doc.horizontal", tint: .indigo) {
            NavigationLink(value: StatisticsCoordinatorRoute.reports) {
                row(
                    "reports.open",
                    value: "",
                    systemImage: "chevron.right",
                    tint: .indigo
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("statistics.reports")
        }
    }

    @ViewBuilder var usageSection: some View {
        card("statistics.usage", systemImage: "chart.bar.doc.horizontal", tint: .blue) {
            row(
                "start.operations",
                value: "\(store.state.stats.totalTransactions)",
                systemImage: "list.bullet.rectangle",
                tint: .blue
            )
            rowDivider

            row(
                "statistics.incomeRecords",
                value: "\(store.state.stats.incomeTransactions)",
                systemImage: "arrow.down.circle",
                tint: .green
            )
            rowDivider

            row(
                "statistics.incomeSum",
                value: StatisticsFormat.amount(store.state.stats.totalIncome),
                systemImage: "arrow.down.left",
                tint: .green,
                valueColor: .green
            )
            rowDivider

            row(
                "statistics.expenseRecords",
                value: "\(store.state.stats.expenseTransactions)",
                systemImage: "arrow.up.circle",
                tint: .red
            )
            rowDivider

            row(
                "statistics.expenseSum",
                value: StatisticsFormat.amount(store.state.stats.totalExpense),
                systemImage: "arrow.up.right",
                tint: .red,
                valueColor: .red
            )
            rowDivider

            row(
                "statistics.transfers",
                value: "\(store.state.stats.transferTransactions)",
                systemImage: "arrow.left.arrow.right",
                tint: .purple
            )
            rowDivider

            row(
                "tab.accounts",
                value: "\(store.state.stats.accounts)",
                systemImage: "creditcard",
                tint: .indigo
            )
            rowDivider

            row(
                "statistics.period",
                value: store.state.periodText,
                systemImage: "calendar",
                tint: .teal
            )
            rowDivider

            row(
                "statistics.totalSum",
                value: StatisticsFormat.amount(store.state.stats.totalNetSum),
                systemImage: "equal.circle",
                tint: .blue,
                emphasized: true
            )
        }
    }

    @ViewBuilder var cacheSection: some View {
        card("statistics.localCache", systemImage: "internaldrive", tint: .orange) {
            row(
                "statistics.waitingForSync",
                value: "\(store.state.stats.pending)",
                systemImage: "clock.arrow.circlepath",
                tint: .orange,
                valueColor: store.state.stats.pending > 0 ? .orange : .secondary
            )
        }
    }
}

// MARK: - Building blocks

private extension StatisticsMacLayout {
    /// Section header + inset rounded card, the macOS counterpart of a grouped
    /// `Form` section.
    @ViewBuilder func card<Content: View>(
        _ title: LocalizedStringKey,
        systemImage: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
                    .textCase(.uppercase)
                    .tracking(0.6)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.leading, 12)

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
    }

    @ViewBuilder func row(
        _ title: LocalizedStringKey,
        value: String,
        systemImage: String,
        tint: Color,
        valueColor: Color = .primary,
        emphasized: Bool = false
    ) -> some View {
        HStack(spacing: 10) {
            badge(systemImage: systemImage, tint: tint)

            Text(title)
                .font(.system(size: 13))

            Spacer(minLength: 16)

            Text(value)
                .font(.system(size: 13, weight: emphasized ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder func badge(systemImage: String, tint: Color) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 22, height: 22)
            .background(tint.opacity(0.15), in: Circle())
    }

    /// Separator indented past the leading badge, like the iOS grouped rows.
    @ViewBuilder var rowDivider: some View {
        Divider()
            .padding(.leading, 46)
    }
}

#endif

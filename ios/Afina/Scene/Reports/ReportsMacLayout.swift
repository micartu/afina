//
//  ReportsMacLayout.swift
//  Afina
//

#if os(macOS)

import AppKit
import Caching
import SwiftUI

/// macOS presentation of the reports screen.
///
/// The system `Form` on macOS renders a plain column list, so the same content
/// is drawn here as inset cards with tinted section headers: the controls stay
/// at the top, the grouped operations follow below.
struct ReportsMacLayout: View {
    @ObservedObject var store: ReportsViewStore

    private let cardBackground = Color(nsColor: .controlBackgroundColor)
    private let windowBackground = Color(nsColor: .windowBackgroundColor)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                controlsSection
                reportSection
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(windowBackground)
        .navigationTitle(L10n.t("reports.title"))
        .onAppear { store.send(.appeared) }
    }
}

// MARK: - Sections

private extension ReportsMacLayout {
    @ViewBuilder var controlsSection: some View {
        card("reports.period", systemImage: "calendar", tint: .teal) {
            HStack(spacing: 8) {
                ForEach(ReportPeriod.allCases) { period in
                    periodButton(period)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            rowDivider

            HStack(spacing: 10) {
                badge(systemImage: "clock", tint: .teal)
                Text(store.state.periodText)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 16)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }

        card("reports.user", systemImage: "person.2", tint: .purple) {
            userPicker
        }

        card("reports.grouping", systemImage: "square.stack.3d.up", tint: .blue) {
            ForEach(Array(ReportGrouping.allCases.enumerated()), id: \.offset) { index, grouping in
                if index > 0 {
                    rowDivider
                }
                groupingRow(grouping)
            }
        }
    }

    @ViewBuilder var reportSection: some View {
        card("reports.title", systemImage: "chart.bar.doc.horizontal", tint: .indigo) {
            if store.state.rows.isEmpty {
                Text("reports.empty.hint")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 16)
            } else {
                row(
                    "reports.summary",
                    value: "\(store.state.operations) · \(amount(store.state.total))",
                    systemImage: "sum",
                    tint: .indigo,
                    emphasized: true
                )

                ForEach(store.state.rows) { item in
                    rowDivider
                    rowView(item)
                }
            }
        }
    }
}

// MARK: - Rows

private extension ReportsMacLayout {
    @ViewBuilder func rowView(_ row: ReportRow) -> some View {
        switch row {
        case let .group(group):
            groupRow(group)
        case let .operation(operation):
            operationRow(operation)
        }
    }

    @ViewBuilder func groupRow(_ group: ReportGroup) -> some View {
        HStack(spacing: 10) {
            Image(systemName: group.dimension.symbolName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Color.secondary.opacity(0.15), in: Circle())

            Text(group.title)
                .font(.system(size: 13, weight: group.depth == 0 ? .semibold : .medium))

            Spacer(minLength: 16)

            Text(amount(group.total))
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(group.total < 0 ? Color.red : Color.green)

            Text(String(group.count))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 28, alignment: .trailing)
        }
        .padding(.leading, CGFloat(group.depth) * 14 + 14)
        .padding(.trailing, 14)
        .padding(.vertical, 9)
    }

    @ViewBuilder func operationRow(_ operation: ReportOperation) -> some View {
        let transaction = operation.transaction
        let tint: Color = transaction.kind.isIncome
            ? .green
            : (transaction.kind.isExpense ? .red : .secondary)

        HStack(spacing: 10) {
            Image(systemName: transaction.kind.symbolName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(tint.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(transaction.details.isEmpty ? transaction.kind.title : transaction.details)
                    .font(.system(size: 13))
                    .lineLimit(1)

                Text(transaction.date, format: .dateTime.day().month().year())
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 16)

            Text(amount(transaction.amount))
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(tint)
        }
        .padding(.leading, CGFloat(operation.depth) * 14 + 14)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
    }

    /// The member filter: a menu of everyone and the members.
    ///
    /// The report opens on everyone, so the row shows a name: the chosen member
    /// limits the whole report, it does not change the grouping.
    @ViewBuilder var userPicker: some View {
        HStack(spacing: 10) {
            badge(systemImage: "person", tint: .purple)
            Text("reports.user")
                .font(.system(size: 13))
            Spacer(minLength: 16)
            Picker("reports.user", selection: userBinding) {
                Text("reports.user.everyone").tag("")
                ForEach(store.state.members) { member in
                    Text(member.displayName).tag(member.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 220)
            .accessibilityIdentifier("reports.user")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    /// `nil` is "everyone", which a `Picker` cannot tag, so the empty id stands
    /// for it here and is turned back into `nil` on the way out.
    var userBinding: Binding<String> {
        Binding(
            get: { store.state.userFilter ?? "" },
            set: { store.send(.selectUser($0.isEmpty ? nil : $0)) }
        )
    }

    @ViewBuilder func groupingRow(_ grouping: ReportGrouping) -> some View {
        let isOn = store.state.grouping.contains(grouping)
        Button {
            store.send(.toggle(grouping: grouping))
        } label: {
            HStack(spacing: 10) {
                badge(systemImage: grouping.symbolName, tint: .blue)
                Text(grouping.title)
                    .font(.system(size: 13))
                Spacer(minLength: 16)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reports.grouping.\(grouping.rawValue)")
    }

    @ViewBuilder func periodButton(_ period: ReportPeriod) -> some View {
        let isOn = store.state.period == period
        Button {
            store.send(.select(period: period))
        } label: {
            Text(period.title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(isOn ? Color.accentColor : Color.secondary.opacity(0.15))
                )
                .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reports.period.\(period.rawValue)")
    }

    func amount(_ value: Double) -> String {
        let formatted = TransactionRowView.format(value)
        return store.state.currency.isEmpty ? formatted : formatted + " " + store.state.currency
    }
}

// MARK: - Building blocks

private extension ReportsMacLayout {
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

    @ViewBuilder var rowDivider: some View {
        Divider()
            .padding(.leading, 46)
    }
}

#endif

//
//  ReportsView.swift
//  Afina
//

import Caching
import SwiftUI

struct ReportsView: View {
    @ObservedObject var store: ReportsViewStore

    var body: some View {
#if os(macOS)
        // macOS has no grouped Form: the screen draws its own cards instead.
        ReportsMacLayout(store: store)
#else
        Form {
            Section {
                periodPicker
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                Text(store.state.periodText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("reports.period")
            }

            Section {
                userPicker
            } header: {
                Text("reports.user")
            }

            Section {
                ForEach(ReportGrouping.allCases) { grouping in
                    groupingRow(grouping)
                }
            } header: {
                Text("reports.grouping")
            } footer: {
                Text("reports.grouping.hint")
            }

            if store.state.rows.isEmpty {
                Section {
                    ContentUnavailableView(
                        "reports.empty.title",
                        systemImage: "chart.bar.doc.horizontal",
                        description: Text("reports.empty.hint")
                    )
                }
            } else {
                Section {
                    ForEach(store.state.rows) { row in
                        rowView(row)
                    }
                } header: {
                    summary
                }
            }
        }
        .onAppear { store.send(.appeared) }
        .refreshable { store.send(.reload) }
        .navigationTitle(L10n.t("reports.title"))
#endif
    }

#if !os(macOS)
    private var periodPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ReportPeriod.allCases) { period in
                    Button {
                        store.send(.select(period: period))
                    } label: {
                        Text(period.title)
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(
                                    store.state.period == period
                                        ? AnyShapeStyle(.tint)
                                        : AnyShapeStyle(Color.secondary.opacity(0.15))
                                )
                            )
                            .foregroundStyle(store.state.period == period ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reports.period.\(period.rawValue)")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    /// The member filter: one row holding a menu of everyone and the members.
    ///
    /// The report opens on everyone, so the row is a name and not a list: the
    /// chosen member limits the whole report, it does not change the grouping.
    private var userPicker: some View {
        Picker(selection: userBinding) {
            Label(L10n.t("reports.user.everyone"), systemImage: "person.2")
                .tag("")
            ForEach(store.state.members) { member in
                Text(member.displayName).tag(member.id)
            }
        } label: {
            Label(L10n.t("reports.user"), systemImage: "person")
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("reports.user")
    }

    /// `nil` is "everyone", which a `Picker` cannot tag, so the empty id stands
    /// for it here and is turned back into `nil` on the way out.
    private var userBinding: Binding<String> {
        Binding(
            get: { store.state.userFilter ?? "" },
            set: { store.send(.selectUser($0.isEmpty ? nil : $0)) }
        )
    }

    private func groupingRow(_ grouping: ReportGrouping) -> some View {
        let isOn = store.state.grouping.contains(grouping)
        return Button {
            store.send(.toggle(grouping: grouping))
        } label: {
            HStack {
                Label(grouping.title, systemImage: grouping.symbolName)
                Spacer()
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reports.grouping.\(grouping.rawValue)")
    }

    private var summary: some View {
        Text(
            L10n.t("reports.summary")
                + " " + String(store.state.operations)
                + " · " + amount(store.state.total)
        )
    }

    private func amount(_ value: Double) -> String {
        let currency = store.state.currency
        let formatted = TransactionRowView.format(value)
        return currency.isEmpty ? formatted : formatted + " " + currency
    }

    @ViewBuilder private func rowView(_ row: ReportRow) -> some View {
        switch row {
        case let .group(group):
            HStack(spacing: 8) {
                Text(group.title)
                    .font(group.depth == 0 ? .subheadline.weight(.semibold) : .footnote.weight(.medium))
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(amount(group.total))
                        .font(.footnote.monospacedDigit())
                    Text(String(group.count))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.leading, CGFloat(group.depth) * 16)
            .listRowBackground(group.depth == 0 ? Color.secondary.opacity(0.08) : Color.clear)
            .accessibilityIdentifier("reports.group.\(group.dimension.rawValue)")

        case let .operation(operation):
            TransactionRowView(
                transaction: operation.transaction,
                accountName: nil,
                currencyCode: store.state.currency
            )
            .padding(.leading, CGFloat(operation.depth) * 16)
        }
    }
#endif
}
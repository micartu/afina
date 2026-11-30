//
//  StartFilterView.swift
//  Afina
//

import Caching
import SwiftUI

/// The sheet behind the filter button of the start screen.
///
/// Every choice is applied at once — the list, the totals and the diagram
/// behind the sheet follow the filters as they are tapped. Reset drops all of
/// them, so the screen returns to the period picked by the range buttons.
struct StartFilterView: View {
    @ObservedObject var store: StartViewStore
    @Environment(\.dismiss) private var dismiss

    private var filter: StartFilter { store.state.filter }

    var body: some View {
        NavigationStack {
            Form {
                periodSection
                accountSection
                memberSection
            }
            .navigationTitle(L10n.t("filter.title"))
#if os(iOS) || os(xrOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("filter.reset") {
                        store.send(.resetFilters)
                    }
                    .disabled(!filter.isActive)
                    .accessibilityIdentifier("filter.reset")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.done") {
                        dismiss()
                    }
                    .accessibilityIdentifier("filter.done")
                }
            }
        }
#if os(iOS) || os(xrOS)
        .presentationDetents([.medium, .large])
#endif
    }
}

// MARK: - Period

private extension StartFilterView {
    @ViewBuilder var periodSection: some View {
        Section {
            Toggle("filter.period.custom", isOn: customPeriodBinding)
                .accessibilityIdentifier("filter.period.custom")

            if filter.isDateActive {
                DatePicker("filter.period.from", selection: startDateBinding, displayedComponents: .date)
                    .accessibilityIdentifier("filter.period.from")

                DatePicker(
                    "filter.period.to",
                    selection: endDateBinding,
                    in: (filter.startDate ?? .distantPast)...,
                    displayedComponents: .date
                )
                .accessibilityIdentifier("filter.period.to")
            }
        } header: {
            Text("filter.period")
        } footer: {
            Text("filter.period.hint")
        }
    }

    /// the custom period replaces the range buttons, so switching it on starts
    /// from the period the buttons show now
    var customPeriodBinding: Binding<Bool> {
        Binding(
            get: { filter.isDateActive },
            set: { isOn in
                guard isOn else {
                    store.send(.dateFilterChanged(start: nil, end: nil))
                    return
                }
                let interval = store.state.range.interval()
                let lastDay = Calendar.current.date(byAdding: .day, value: -1, to: interval.end)
                    ?? interval.end
                store.send(.dateFilterChanged(start: interval.start, end: lastDay))
            }
        )
    }

    var startDateBinding: Binding<Date> {
        Binding(
            get: { filter.startDate ?? Date() },
            set: { store.send(.dateFilterChanged(start: $0, end: filter.endDate)) }
        )
    }

    var endDateBinding: Binding<Date> {
        Binding(
            get: { filter.endDate ?? filter.startDate ?? Date() },
            set: { store.send(.dateFilterChanged(start: filter.startDate, end: $0)) }
        )
    }
}

// MARK: - Account and member

private extension StartFilterView {
    @ViewBuilder var accountSection: some View {
        Section {
            FilterChipRow(
                chips: [FilterChip(id: "", title: L10n.t("filter.anyAccount"), symbolName: "square.stack.3d.up")]
                    + store.state.accounts.map {
                        FilterChip(id: $0.id, title: $0.name, symbolName: $0.kind.image)
                    },
                selectedId: filter.accountId ?? "",
                accessibilityPrefix: "filter.account"
            ) { id in
                store.send(.accountFilterChanged(id.isEmpty ? nil : id))
            }
        } header: {
            Text("filter.account")
        }
    }

    @ViewBuilder var memberSection: some View {
        Section {
            FilterChipRow(
                chips: [FilterChip(id: "", title: L10n.t("filter.anyMember"), symbolName: "person.2")]
                    + store.state.users.map {
                        FilterChip(id: $0.id, title: $0.displayName, symbolName: "person")
                    },
                selectedId: filter.userId ?? "",
                accessibilityPrefix: "filter.member"
            ) { id in
                store.send(.userFilterChanged(id.isEmpty ? nil : id))
            }
        } header: {
            Text("filter.member")
        } footer: {
            Text("filter.member.hint")
        }
    }
}

// MARK: - Chips

/// One button of a filter group: the empty id is the "any" choice.
private struct FilterChip: Identifiable, Hashable {
    let id: String
    let title: String
    let symbolName: String
}

/// A wrapped row of buttons where exactly one is on; tapping the chosen one
/// again drops the filter.
private struct FilterChipRow: View {
    let chips: [FilterChip]
    let selectedId: String
    let accessibilityPrefix: String
    let onSelect: (String) -> Void

    var body: some View {
        FilterChipLayout(spacing: 8) {
            ForEach(chips) { chip in
                let isOn = chip.id == selectedId
                Button {
                    // the "any" chip stays on, the others toggle off
                    onSelect(chip.id == selectedId && !chip.id.isEmpty ? "" : chip.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: chip.symbolName)
                            .font(.caption2)
                        Text(chip.title)
                            .font(.footnote.weight(.medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(
                            isOn
                                ? AnyShapeStyle(.tint)
                                : AnyShapeStyle(Color.secondary.opacity(0.15))
                        )
                    )
                    .foregroundStyle(isOn ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(accessibilityPrefix).\(chip.id)")
            }
        }
        .padding(.vertical, 2)
    }
}

/// Lays the chips out in as many lines as the width needs.
private struct FilterChipLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widestRow = max(widestRow, x - spacing)
        }

        return CGSize(
            width: maxWidth.isFinite ? maxWidth : widestRow,
            height: y + rowHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: x, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

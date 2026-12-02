//
//  ImportReviewView.swift
//  Afina
//
//  The operations of the statement, each with the category it is filed under.
//
//  The categories the user picked in an earlier import of the same bank are
//  already applied, so a statement a user has imported before is a single
//  "Import" tap; anything new shows the bank's own bucket and waits for a pick.
//

import Caching
import SwiftUI

struct ImportReviewView: View {
    @ObservedObject var store: ImportStore

    var body: some View {
        List {
            summarySection

            Section {
                if store.state.isLoading {
                    HStack {
                        ProgressView()
                        Text("import.readingCategories")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(store.state.rows) { row in
                        ImportRowCell(row: row) { choice in
                            store.send(.categoryChanged(rowId: row.id, choice: choice))
                        }
                    }
                }
            } header: {
                HStack {
                    Text("import.operations")
                    Spacer()
                    Text(verbatim: "\(store.state.rows.count)")
                        .monospacedDigit()
                }
            } footer: {
                Text("import.categoryHint")
            }
        }
        .navigationTitle(L10n.t("import.title"))
#if os(iOS) || os(xrOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { store.send(.cancelTapped) }
                    .accessibilityIdentifier("import.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(store.state.isImporting ? L10n.t("import.importing") : L10n.t("import.confirm")) {
                    store.send(.confirmTapped)
                }
                .disabled(!store.state.canImport)
                .accessibilityIdentifier("import.confirm")
            }
        }
        .onAppear { store.send(.appeared) }
    }

    private var summarySection: some View {
        Section {
            HStack {
                Text("import.account")
                Spacer()
                Text(store.state.accountName.isEmpty ? L10n.t("import.accountUnknown") : store.state.accountName)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            .font(.subheadline)

            HStack {
                Text("import.operationsFound")
                Spacer()
                Text(verbatim: "\(store.state.rows.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.subheadline)

            HStack {
                Text("import.totalIncome")
                Spacer()
                Text(store.state.totalIncome.currencyText)
                    .foregroundStyle(.green)
                    .monospacedDigit()
            }
            .font(.subheadline)

            HStack {
                Text("import.totalExpense")
                Spacer()
                Text(store.state.totalExpense.currencyText)
                    .foregroundStyle(.red)
                    .monospacedDigit()
            }
            .font(.subheadline)
        } header: {
            Text("import.summary")
        } footer: {
            if store.state.rememberedCount > 0 {
                Text(L10n.t("import.rememberedHint", count: store.state.rememberedCount))
            }
        }
    }
}

// MARK: - Row

private struct ImportRowCell: View {
    let row: ImportRow
    let onPick: (ImportCategoryChoice) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            categoryPicker

            VStack(alignment: .leading, spacing: 3) {
                Text(row.descriptionText)
                    .font(.subheadline)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Text(row.dateText)
                    if !row.parsed.bankCategory.isEmpty {
                        Text(verbatim: "·")
                        Text(row.parsed.bankCategory)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if let balance = row.parsed.balance {
                    Text(L10n.t("import.balance") + " " + balance.currencyText)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 8)

            Text(row.parsed.amount.currencyText)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(row.parsed.amount >= 0 ? Color.green : Color.red)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 2)
    }

    /// the category of the row, on the left, as the statement's own column
    private var categoryPicker: some View {
        Menu {
            ForEach(row.options) { option in
                Button {
                    onPick(option)
                } label: {
                    if option.id == row.choice.id {
                        Label(option.name, systemImage: "checkmark")
                    } else {
                        Text(option.name)
                    }
                }
            }
        } label: {
            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: row.choice.hexColor))
                    .frame(width: 26, height: 4)

                Text(row.choice.name)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.secondary)

                // the marker of a bucket the statement itself provides
                if row.choice.isProviderBucket {
                    Text("import.categoryMarker")
                        .font(.system(size: 8).weight(.bold))
                        .tracking(0.4)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: 74, alignment: .top)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityIdentifier("import.row.category")
        .accessibilityLabel(row.choice.name)
    }
}

// MARK: - Formatting

private extension Double {
    /// `1 234,56 ₽` — the amounts of a statement are read in the interface
    /// currency, the sign is shown by the colour of the row instead
    var currencyText: String {
        formatted(
            .number
                .precision(.fractionLength(2))
                .grouping(.automatic)
        )
    }
}

extension Color {
    /// `#rrggbb`, the colour notation the API service stores
    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else {
            self = .gray
            return
        }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
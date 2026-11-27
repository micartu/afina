//
//  TransactionRowView.swift
//  Afina
//

import Caching
import SwiftUI

struct TransactionRowView: View {
    let transaction: FinanceTransaction
    let accountName: String?
    let currencyCode: String

    private var amountColor: Color {
        switch transaction.kind {
        case .income: return .green
        case .expense: return .red
        case .transfer: return .secondary
        }
    }

    private var amountText: String {
        let sign = transaction.amount < 0 ? "−" : "+"
        return sign + Self.format(abs(transaction.amount)) + " " + currencyCode
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: transaction.kind.symbolName)
                .font(.body)
                .frame(width: 32, height: 32)
                .background(amountColor.opacity(0.12), in: Circle())
                .foregroundStyle(amountColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.details.isEmpty ? transaction.kind.localizedTitle : transaction.details)
                    .font(.body)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(transaction.date, format: .dateTime.day().month().year())
                    if let accountName {
                        Text("·")
                        Text(accountName)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(amountText)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(amountColor)
                if transaction.isDirty {
                    Text("common.notSynced")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        }
        .contentShape(Rectangle())
    }

    static func format(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = (value == value.rounded()) ? 0 : 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

extension TransactionKind {
    var symbolName: String {
        switch self {
        case .income: return "arrow.down.left"
        case .expense: return "arrow.up.right"
        case .transfer: return "arrow.left.arrow.right"
        }
    }
}

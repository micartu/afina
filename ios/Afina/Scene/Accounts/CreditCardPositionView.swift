//
//  CreditCardPositionView.swift
//  Afina
//

import Caching
import SwiftUI

/// How much of a credit card limit is still available and how much is owed right now.
/// Shared by the accounts list, the account screen and the editor, so the same numbers
/// are always shown with the same words.
struct CreditCardPositionView: View {
    let position: CreditCardPosition
    let currencyCode: String
    /// the list row shows the compact variant: one line plus the progress bar
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            if let available = position.available {
                HStack(spacing: 6) {
                    Text("accounts.availableCredit")
                    Spacer(minLength: 8)
                    Text(amount(available))
                        .monospacedDigit()
                        .foregroundStyle(position.isOverLimit ? .red : .primary)
                }
                .font(compact ? .caption : .callout)
                .accessibilityIdentifier("credit.available")

                ProgressView(value: position.usedFraction)
                    .tint(position.isOverLimit ? .red : .accentColor)
                    .accessibilityIdentifier("credit.usage")
            }

            HStack(spacing: 6) {
                Text("accounts.currentDebt")
                Spacer(minLength: 8)
                Text(amount(position.debt))
                    .monospacedDigit()
                    .foregroundStyle(position.debt > 0 ? .red : .secondary)
            }
            .font(compact ? .caption : .callout)
            .accessibilityIdentifier("credit.debt")

            if !compact, let limit = position.limit {
                HStack(spacing: 6) {
                    Text("accounts.creditLimit")
                    Spacer(minLength: 8)
                    Text(amount(limit))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .accessibilityIdentifier("credit.limit")
            }

            if position.isOverLimit {
                Text("accounts.creditLimitExceeded")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("credit.overLimit")
            }
        }
        .contentShape(Rectangle())
    }

    private func amount(_ value: Double) -> String {
        TransactionRowView.format(value) + " " + currencyCode
    }
}
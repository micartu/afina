//
//  StartView.swift
//  Afina
//

import Caching
import SwiftUI

struct StartView: View {
    @ObservedObject var store: StartViewStore
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            header

            if store.state.isLoading {
                Spacer()
                ProgressView()
                Spacer()
            } else {
                List {
                    Section {
                        ForEach(store.state.visibleTransactions) { transaction in
                            Button {
                                store.send(.transactionTapped(transaction))
                            } label: {
                                TransactionRowView(
                                    transaction: transaction,
                                    accountName: store.state.accountName(for: transaction),
                                    currencyCode: store.state.currencyCode
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("start.transaction.\(transaction.id)")
                        }
                    } header: {
                        Text("Operations")
                    }
                }
                .listStyle(.plain)
                .refreshable {
                    store.send(.reload)
                }
            }
        }
        .navigationTitle("Start")
#if os(iOS) || os(xrOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            let trailingButton = Button {
                store.send(.createTransactionTapped)
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityIdentifier("start.add")
#if os(iOS) || os(xrOS)
            ToolbarItem(placement: .topBarTrailing) {
                trailingButton
            }
#else
            ToolbarItem() {
                trailingButton
            }
#endif
        }
        .onAppear { store.send(.appeared) }
    }
}

// MARK: - Header

private extension StartView {
    @ViewBuilder var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search operations", text: $searchText)
#if os(iOS) || os(xrOS)
                    .textInputAutocapitalization(.never)
#endif
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("start.search")
                    .onChange(of: searchText) { _, newValue in
                        store.send(.queryChanged(newValue))
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)

            MoneyFlowChart(
                buckets: store.state.buckets,
                currencyCode: store.state.currencyCode
            )
            .padding(.horizontal, 16)

            HStack(spacing: 16) {
                total(title: "Income", value: store.state.totalIncome, color: .green)
                total(title: "Expenses", value: store.state.totalExpense, color: .red)
                total(title: "Net", value: store.state.totalIncome - store.state.totalExpense, color: .primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            RangePicker(selected: store.state.range) { range in
                store.send(.rangeChanged(range))
            }
        }
        .padding(.vertical, 8)
#if os(iOS) || os(xrOS)
        .background(Color(uiColor: .systemBackground))
#else
//        .background {
//            Color(.systemGray)
//        }
#endif
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    @ViewBuilder func total(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("\(TransactionRowView.format(value)) \(store.state.currencyCode)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

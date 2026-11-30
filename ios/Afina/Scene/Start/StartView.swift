//
//  StartView.swift
//  Afina
//

import Caching
import SwiftUI

struct StartView: View {
    @ObservedObject var store: StartViewStore
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var searchText = ""
    @State private var isFilterPresented = false

    var body: some View {
        VStack(spacing: 0) {
            header

            if store.state.isLoading {
                Spacer()
                ProgressView()
                Spacer()
            } else if verticalSizeClass == .regular {
                List {
                    Section {
                        if store.state.visibleTransactions.isEmpty {
                            Text("start.noOperations")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("start.empty")
                        }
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
                        Text("start.operations")
                    }
                }
                .listStyle(.plain)
                .refreshable {
                    store.send(.reload)
                }
            }
        }
        .navigationTitle(L10n.t("tab.start"))
#if os(iOS) || os(xrOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            let leadingButton = Button {
                isFilterPresented = true
            } label: {
                Image(systemName: store.state.filter.isActive
                    ? "line.3.horizontal.decrease.circle.fill"
                    : "line.3.horizontal.decrease.circle")
            }
            // a chosen filter tints the button, so the screen shows at a glance
            // that the list is narrowed down
            .tint(store.state.filter.isActive ? Color.accentColor : Color.primary)
            .accessibilityLabel(L10n.t("start.filter"))
            .accessibilityIdentifier("start.filter")

            let trailingButton = Button {
                store.send(.createTransactionTapped)
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityIdentifier("start.add")
#if os(iOS) || os(xrOS)
            ToolbarItem(placement: .topBarLeading) {
                leadingButton
            }
            ToolbarItem(placement: .topBarTrailing) {
                trailingButton
            }
#else
            ToolbarItem() {
                leadingButton
            }
            ToolbarItem() {
                trailingButton
            }
#endif
        }
        .sheet(isPresented: $isFilterPresented) {
            StartFilterView(store: store)
        }
        .onAppear { store.send(.appeared) }
    }
}

// MARK: - Header

private extension StartView {
    @ViewBuilder var header: some View {
        VStack(spacing: 12) {
            if verticalSizeClass == .regular {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("start.search", text: $searchText)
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
            }

            if verticalSizeClass == .compact {
                MoneyFlowChart(
                    buckets: store.state.buckets,
                    currencyCode: store.state.currencyCode
                )
                .padding(.horizontal, 16)
            }

            HStack(spacing: 16) {
                total(title: "transactionKind.income", value: store.state.totalIncome, color: .green)
                total(title: "start.expenses", value: store.state.totalExpense, color: .red)
                total(title: "start.net", value: store.state.totalIncome - store.state.totalExpense, color: .primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            RangePicker(selected: store.state.selectedRange) { range in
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

    @ViewBuilder func total(title: LocalizedStringKey, value: Double, color: Color) -> some View {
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

//
//  AccountsViewStateTests.swift
//  AfinaTests
//
//  The Accounts tab mirrors the web page, which hides the accounts whose balance
//  is zero until "Show empty accounts" is ticked. Here the cutoff is a fraction of
//  a cent, because imported operations leave fractions behind. These tests pin that
//  rule and the states the view switches between, without a UI.
//

@testable import Afina
import Caching
import XCTest

final class AccountsViewStateTests: XCTestCase {
    private func summary(id: String, balance: Double) -> AccountSummary {
        AccountSummary(
            account: FinanceAccount(
                id: id,
                familyId: "family",
                name: "Account \(id)",
                kind: .checking,
                currency: "EUR",
                initialBalance: 0
            ),
            transactionsCount: balance == 0 ? 0 : 1,
            balance: balance
        )
    }

    private func loaded(_ summaries: [AccountSummary]) -> AccountsViewState {
        var state = AccountsViewState()
        state.summaries = summaries
        state.isLoading = false
        return state
    }

    // MARK: visibility

    /// the web page filters on a zero balance, so an empty account stays hidden by default
    func testEmptyAccountsAreHiddenByDefault() {
        let state = loaded([summary(id: "a", balance: 120), summary(id: "b", balance: 0)])

        XCTAssertFalse(state.showEmptyAccounts)
        XCTAssertEqual(state.visibleSummaries.map(\.account.id), ["a"])
    }

    func testTheToggleListsEmptyAccountsAsWell() {
        var state = loaded([summary(id: "a", balance: 120), summary(id: "b", balance: 0)])
        state.showEmptyAccounts = true

        XCTAssertEqual(state.visibleSummaries.map(\.account.id), ["a", "b"])
    }

    /// a card in debt is not empty
    func testNegativeBalancesStayVisible() {
        let state = loaded([summary(id: "a", balance: -7.5), summary(id: "b", balance: 0)])

        XCTAssertEqual(state.visibleSummaries.map(\.account.id), ["a"])
        XCTAssertEqual(state.visibleSummaries.first?.balance, -7.5)
    }

    /// imported operations leave fractions of a cent behind: a balance this close
    /// to zero is empty, whether it is a surplus or a leftover debit
    func testBalancesThatOnlyRoundToZeroAreHidden() {
        let state = loaded([
            summary(id: "a", balance: 0.0004),
            summary(id: "b", balance: -0.0004),
            summary(id: "c", balance: 0.4),
        ])

        XCTAssertEqual(state.visibleSummaries.map(\.account.id), ["c"])
    }

    /// the cutoff is where the account starts to matter again
    func testTheCutoffKeepsBalancesAtTheLimit() {
        let state = loaded([
            summary(id: "a", balance: AccountsViewState.emptyBalanceCutoff),
            summary(id: "b", balance: -AccountsViewState.emptyBalanceCutoff),
            summary(id: "c", balance: 0.0009),
        ])

        XCTAssertEqual(state.visibleSummaries.map(\.account.id), ["a", "b"])
    }

    // MARK: states of the view

    func testNoCachedAccountIsTheEmptyTab() {
        let state = loaded([])

        XCTAssertTrue(state.isEmpty)
        XCTAssertFalse(state.hasNoAccountsWithBalance)
    }

    /// accounts exist, every one of them is empty: the view has to say so
    func testAllEmptyAccountsAskForTheToggle() {
        let state = loaded([summary(id: "a", balance: 0), summary(id: "b", balance: -0.0005)])

        XCTAssertFalse(state.isEmpty)
        XCTAssertTrue(state.hasNoAccountsWithBalance)
        XCTAssertTrue(state.visibleSummaries.isEmpty)
    }

    func testAccountsWithABalanceHideTheHint() {
        let state = loaded([summary(id: "a", balance: 120), summary(id: "b", balance: 0)])

        XCTAssertFalse(state.hasNoAccountsWithBalance)
        XCTAssertEqual(state.visibleSummaries.count, 1)
    }

    /// ticking the toggle on a family of empty accounts has to bring them back
    func testTheHintDisappearsOnceEmptyAccountsAreShown() {
        var state = loaded([summary(id: "a", balance: 0), summary(id: "b", balance: 0)])
        state.showEmptyAccounts = true

        XCTAssertFalse(state.hasNoAccountsWithBalance)
        XCTAssertEqual(state.visibleSummaries.count, 2)
    }
}

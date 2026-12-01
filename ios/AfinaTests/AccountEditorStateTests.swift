//
//  AccountEditorStateTests.swift
//  AfinaTests
//
//  The editor is the only place where a credit limit is typed in, so its parsing
//  and validation rules are checked without a UI: an empty field is a card without
//  a limit, a negative or unreadable one must block saving.
//

@testable import Afina
import Caching
import XCTest

final class AccountEditorStateTests: XCTestCase {
    private func state(kind: AccountKind = .creditCard) -> AccountEditorState {
        var state = AccountEditorState()
        state.name = "Card"
        state.kind = kind
        state.initialBalanceText = "0"
        return state
    }

    // MARK: parsing

    func testEmptyLimitIsNoLimit() {
        XCTAssertNil(state().creditLimit)
    }

    func testLimitAcceptsCommaAsDecimalSeparator() {
        var state = state()
        state.creditLimitText = "1000,50"
        XCTAssertEqual(state.creditLimit, 1000.5)
    }

    func testNegativeLimitIsRejected() {
        var state = state()
        state.creditLimitText = "-500"
        XCTAssertNil(state.creditLimit)
        XCTAssertFalse(state.hasValidCreditLimit)
        XCTAssertFalse(state.canSave)
    }

    func testUnreadableLimitIsRejected() {
        var state = state()
        state.creditLimitText = "abc"
        XCTAssertNil(state.creditLimit)
        XCTAssertFalse(state.hasValidCreditLimit)
        XCTAssertFalse(state.canSave)
    }

    func testZeroLimitIsAllowed() {
        var state = state()
        state.creditLimitText = "0"
        XCTAssertEqual(state.creditLimit, 0)
        XCTAssertTrue(state.hasValidCreditLimit)
        XCTAssertTrue(state.canSave)
    }

    func testValidLimitEnablesSaving() {
        var state = state()
        state.creditLimitText = "2000"
        XCTAssertTrue(state.canSave)
    }

    // MARK: position

    func testPositionUsesTheTypedLimitAndTheResultingBalance() {
        var state = state()
        state.initialBalanceText = "-200"
        state.creditLimitText = "1000"

        XCTAssertEqual(state.balance, -200)
        XCTAssertEqual(state.creditPosition?.available, 800)
        XCTAssertEqual(state.creditPosition?.debt, 200)
    }

    func testPositionIncludesTheRecordedTransactions() {
        var state = state()
        state.initialBalanceText = "-100"
        state.transactionsTotal = -150
        state.creditLimitText = "1000"

        XCTAssertEqual(state.balance, -250)
        XCTAssertEqual(state.creditPosition?.debt, 250)
        XCTAssertEqual(state.creditPosition?.available, 750)
    }

    func testPositionWithoutALimitHasNoAvailableAmount() {
        var state = state()
        state.initialBalanceText = "-200"

        XCTAssertNil(state.creditPosition?.available)
        XCTAssertFalse(state.creditPosition?.isOverLimit ?? true)
    }

    func testPositionIsHiddenForEveryOtherKind() {
        var state = state(kind: .checking)
        state.creditLimitText = "1000"

        XCTAssertNil(state.creditPosition)
    }
}
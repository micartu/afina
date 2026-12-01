//
//  CreditCardPositionTests.swift
//  CachingTests
//
//  A credit card is the only account kind which shows a limit and a debt, so the
//  math lives in one place and is checked here instead of in every screen.
//

@testable import Caching
import XCTest

final class CreditCardPositionTests: XCTestCase {
    private func card(balance: Double, limit: Double?) -> CreditCardPosition {
        CreditCardPosition(limit: limit, balance: balance)
    }

    // MARK: debt

    func testDebtIsTheNegativeBalance() {
        XCTAssertEqual(card(balance: -250, limit: 1000).debt, 250)
    }

    func testPositiveBalanceHasNoDebt() {
        XCTAssertEqual(card(balance: 120, limit: 1000).debt, 0)
    }

    func testZeroBalanceHasNoDebt() {
        XCTAssertEqual(card(balance: 0, limit: 1000).debt, 0)
    }

    // MARK: limit

    func testAvailableLimitIsTheRemainder() {
        XCTAssertEqual(card(balance: -250, limit: 1000).available, 750)
    }

    func testAvailableLimitWithoutLimitIsUnknown() {
        XCTAssertNil(card(balance: -250, limit: nil).available)
    }

    func testAvailableLimitGoesNegativeWhenOverTheLimit() {
        XCTAssertEqual(card(balance: -1200, limit: 1000).available, -200)
    }

    // MARK: over limit

    func testOverLimitWhenDebtExceedsTheLimit() {
        let position = card(balance: -1200, limit: 1000)
        XCTAssertTrue(position.isOverLimit)
        XCTAssertEqual(position.available, -200)
    }

    func testNotOverLimitWithoutALimit() {
        XCTAssertFalse(card(balance: -1200, limit: nil).isOverLimit)
    }

    func testNotOverLimitAtExactlyTheLimit() {
        XCTAssertFalse(card(balance: -1000, limit: 1000).isOverLimit)
    }

    // MARK: usage

    func testUsedFractionIsTheShareOfTheLimit() {
        XCTAssertEqual(card(balance: -250, limit: 1000).usedFraction, 0.25, accuracy: 0.0001)
    }

    func testUsedFractionIsClampedForTheProgressBar() {
        XCTAssertEqual(card(balance: -1200, limit: 1000).usedFraction, 1)
    }

    func testUsedFractionWithoutALimitIsZero() {
        XCTAssertEqual(card(balance: -250, limit: nil).usedFraction, 0)
    }

    func testUsedFractionWithAZeroLimitIsZero() {
        XCTAssertEqual(card(balance: -250, limit: 0).usedFraction, 0)
    }

    // MARK: account kinds

    func testCreditPositionExistsOnlyForACreditCard() {
        let creditCard = FinanceAccount(
            id: "acc-card", familyId: "fam-1", name: "Card",
            kind: .creditCard, currency: "EUR", initialBalance: 0, creditLimit: 1000
        )
        let checking = FinanceAccount(
            id: "acc-main", familyId: "fam-1", name: "Main",
            kind: .checking, currency: "EUR", initialBalance: 0, creditLimit: 1000
        )

        XCTAssertEqual(creditCard.creditPosition(balance: -100)?.available, 900)
        XCTAssertNil(checking.creditPosition(balance: -100))
    }

    func testLimitIsDroppedForNonCreditKinds() {
        let account = FinanceAccount(
            id: "acc-main", familyId: "fam-1", name: "Main",
            kind: .savings, currency: "EUR", initialBalance: 0, creditLimit: 1000
        )

        XCTAssertNil(account.creditLimit)
    }
}
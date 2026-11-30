//
//  ReportsBuilderTests.swift
//  AfinaTests
//

import Caching
import XCTest
@testable import Afina

/// The report is a plain function of the cached records, so the levels, the
/// sums and the period filter are checked without any UI.
final class ReportsBuilderTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 3, day: 17, hour: 12))!

    // MARK: - fixtures

    private func transaction(
        _ id: String,
        amount: Double,
        categoryId: String? = nil,
        actorUserId: String? = nil,
        accountId: String = "acc-main",
        kind: TransactionKind = .expense,
        day: Int = 10
    ) -> FinanceTransaction {
        FinanceTransaction(
            id: id,
            accountId: accountId,
            categoryId: categoryId,
            actorUserId: actorUserId,
            amount: kind.signedAmount(amount),
            date: calendar.date(from: DateComponents(year: 2026, month: 3, day: day))!,
            details: id,
            kind: kind
        )
    }

    private let accounts = [
        FinanceAccount(
            id: "acc-main", familyId: "fam-1", name: "Main",
            kind: .checking, currency: "EUR", initialBalance: 0
        ),
        FinanceAccount(
            id: "acc-cash", familyId: "fam-1", name: "Cash",
            kind: .cash, currency: "EUR", initialBalance: 0
        )
    ]

    private let users = [
        FinanceUser(id: "user-anna", familyId: "fam-1", email: "a@example.com", displayName: "Anna")
    ]

    private let categories = [
        FinanceCategory(id: "cat-groceries", name: "Groceries")
    ]

    private func rows(
        _ transactions: [FinanceTransaction],
        grouping: Set<ReportGrouping>,
        period: ReportPeriod = .lastMonth,
        userFilter: String? = nil
    ) -> [ReportRow] {
        ReportsBuilder.rows(
            transactions: transactions,
            users: users,
            accounts: accounts,
            categories: categories,
            grouping: grouping,
            interval: period.interval(now: now, calendar: calendar),
            userFilter: userFilter
        )
    }

    // MARK: - period

    func testDefaultPeriodRunsFromTheFirstDayOfTheMonthThroughToday() {
        let interval = ReportPeriod.lastMonth.interval(now: now, calendar: calendar)

        XCTAssertEqual(interval.start, calendar.date(from: DateComponents(year: 2026, month: 3, day: 1)))
        // the end is exclusive: it has to cover the whole of today
        XCTAssertEqual(interval.end, calendar.date(from: DateComponents(year: 2026, month: 3, day: 18)))
    }

    func testPreviousMonthCoversTheWholeMonth() {
        let interval = ReportPeriod.previousMonth.interval(now: now, calendar: calendar)

        XCTAssertEqual(interval.start, calendar.date(from: DateComponents(year: 2026, month: 2, day: 1)))
        XCTAssertEqual(interval.end, calendar.date(from: DateComponents(year: 2026, month: 3, day: 1)))
    }

    func testPreviousYearCoversTheWholeYear() {
        let interval = ReportPeriod.previousYear.interval(now: now, calendar: calendar)

        XCTAssertEqual(interval.start, calendar.date(from: DateComponents(year: 2025, month: 1, day: 1)))
        XCTAssertEqual(interval.end, calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
    }

    func testOperationsOutsideThePeriodAreDropped() {
        var february = transaction("before", amount: 10, day: 1)
        february.date = calendar.date(from: DateComponents(year: 2026, month: 2, day: 28))!

        let rows = rows(
            [transaction("inside", amount: 10, day: 5), february, transaction("future", amount: 10, day: 25)],
            grouping: [.category]
        )

        XCTAssertEqual(rows.operationIDs, ["inside"])
    }

    // MARK: - grouping

    func testGroupingByCategorySumsTheOperationsOfEachGroup() {
        let rows = rows(
            [
                transaction("a", amount: 10, categoryId: "cat-groceries"),
                transaction("b", amount: 15, categoryId: "cat-groceries"),
                transaction("c", amount: 7)
            ],
            grouping: [.category]
        )

        let groups = rows.groups
        XCTAssertEqual(groups.count, 2)
        // the biggest bucket comes first
        XCTAssertEqual(groups[0].title, "Groceries")
        XCTAssertEqual(groups[0].total, -25)
        XCTAssertEqual(groups[0].count, 2)
        XCTAssertEqual(groups[0].depth, 0)
        // the operations without a category share one group
        XCTAssertEqual(groups[1].title, L10n.t("reports.noCategory"))
        XCTAssertEqual(groups[1].total, -7)
        XCTAssertEqual(rows.operationIDs.count, 3)
    }

    func testGroupingByUserAndAccountNestsTheLevelsInTheirFixedOrder() {
        let rows = rows(
            [
                transaction("a", amount: 10, categoryId: "cat-groceries", actorUserId: "user-anna", accountId: "acc-main"),
                transaction("b", amount: 5, categoryId: "cat-groceries", actorUserId: nil, accountId: "acc-cash")
            ],
            grouping: [.category, .user, .account]
        )

        let groups = rows.groups
        // the category, then a user, the accounts of that user, then the user
        // without a name and its accounts
        XCTAssertEqual(groups.map(\.depth), [0, 1, 2, 1, 2])
        XCTAssertEqual(groups.map(\.dimension), [.category, .user, .account, .user, .account])
        XCTAssertEqual(
            groups.map(\.title),
            ["Groceries", "Anna", "Main", L10n.t("reports.noUser"), "Cash"]
        )
        XCTAssertEqual(groups.map(\.id).count, Set(groups.map(\.id)).count, "every group id is unique")
    }

    func testTheSelectionOrderDoesNotChangeTheNesting() {
        // the user picks the account first and the category last: the list still
        // nests the category above the account
        let rows = rows(
            [transaction("a", amount: 10, categoryId: "cat-groceries", accountId: "acc-main")],
            grouping: [.account, .category]
        )

        XCTAssertEqual(rows.groups.map(\.dimension), [.category, .account])
    }

    func testWithoutAGroupingEveryOperationIsListedNewestFirst() {
        let rows = rows(
            [transaction("old", amount: 10, day: 5), transaction("new", amount: 5, day: 12)],
            grouping: []
        )

        XCTAssertTrue(rows.groups.isEmpty)
        XCTAssertEqual(rows.operationIDs, ["new", "old"])
    }

    func testAnUnknownRecordIsShownAsUnknownInsteadOfDisappearing() {
        let rows = rows(
            [transaction("a", amount: 10, categoryId: "cat-gone")],
            grouping: [.category]
        )

        XCTAssertEqual(rows.groups.map(\.title), [L10n.t("reports.unknownCategory")])
    }

    func testAnEmptyPeriodProducesNoRows() {
        let rows = rows([transaction("a", amount: 10, day: 1)], grouping: [.category], period: .previousYear)
        XCTAssertTrue(rows.isEmpty)
    }

    // MARK: - sums

    func testSumsSplitIncomeAndExpense() {
        let sums = [
            transaction("a", amount: 100, kind: .income),
            transaction("b", amount: 40, kind: .expense),
            transaction("c", amount: 70, kind: .expense)
        ].reportSums

        XCTAssertEqual(sums.total, -10)
        XCTAssertEqual(sums.income, 100)
        XCTAssertEqual(sums.expense, -110)
    }

    // MARK: - member filter

    func testTheMemberFilterKeepsOnlyTheOperationsOfThatMember() {
        let transactions = [
            transaction("a", amount: 10, actorUserId: "user-anna"),
            transaction("b", amount: 20, actorUserId: "user-bob")
        ]

        let all = rows(transactions, grouping: [])
        let anna = rows(transactions, grouping: [], userFilter: "user-anna")

        XCTAssertEqual(Set(all.operationIDs), ["a", "b"])
        XCTAssertEqual(anna.operationIDs, ["a"])
    }

    func testTheMemberFilterAlsoLimitsTheGroupSums() {
        let transactions = [
            transaction("a", amount: 10, categoryId: "cat-groceries", actorUserId: "user-anna"),
            transaction("b", amount: 25, categoryId: "cat-groceries", actorUserId: "user-bob")
        ]

        let groups = rows(transactions, grouping: [.category], userFilter: "user-anna").groups

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.title, "Groceries")
        XCTAssertEqual(groups.first?.total, -10)
        XCTAssertEqual(groups.first?.count, 1)
    }

    func testTheShownOperationsAndTheRowsAgree() {
        let transactions = [
            transaction("a", amount: 10, actorUserId: "user-anna"),
            transaction("b", amount: 20, actorUserId: "user-bob"),
            // this one lies after today, so the period drops it: the member
            // filter must not resurrect it
            transaction("c", amount: 30, actorUserId: "user-anna", day: 25)
        ]
        let interval = ReportPeriod.lastMonth.interval(now: now, calendar: calendar)

        let shown = ReportsBuilder.shown(
            transactions: transactions,
            interval: interval,
            userFilter: "user-anna"
        )
        let listed = rows(transactions, grouping: [], userFilter: "user-anna").operationIDs

        XCTAssertEqual(shown.map(\.id), listed)
        XCTAssertEqual(listed, ["a"])
    }

    func testAMemberWithoutOperationsProducesAnEmptyReport() {
        let transactions = [transaction("a", amount: 10, actorUserId: "user-bob")]

        let built = rows(transactions, grouping: [.category], userFilter: "user-anna")

        XCTAssertTrue(built.isEmpty)
    }

    func testSeveralAccountsProduceAReportPerAccount() {
        let rows = rows(
            [
                transaction("a", amount: 10, accountId: "acc-main"),
                transaction("b", amount: 10, accountId: "acc-cash")
            ],
            grouping: [.account]
        )

        XCTAssertEqual(Set(rows.groups.map(\.title)), ["Main", "Cash"])
    }
}

// MARK: - helpers

private extension Array where Element == ReportRow {
    var groups: [ReportGroup] {
        compactMap {
            if case let .group(group) = $0 { return group }
            return nil
        }
    }

    /// the ids of the operations, in the order they are listed
    var operationIDs: [String] {
        compactMap {
            if case let .operation(operation) = $0 { return operation.transaction.id }
            return nil
        }
    }
}

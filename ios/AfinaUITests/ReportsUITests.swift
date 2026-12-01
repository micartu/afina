//
//  ReportsUITests.swift
//  AfinaUITests
//

import XCTest

/// The Reports screen reached from the Statistics tab.
///
/// The screen puts the two controls that change the list at the top: the
/// period and the grouping. The test proves that both of them actually change
/// what is listed below.
final class ReportsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTheReportsScreenGroupsTheSeededOperations() throws {
        let app = launch()

        app.tabBars.buttons["Statistics"].tap()

        let open = app.buttons["statistics.reports"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "the Statistics tab offers no way into the reports")
        open.tap()

        // the period is on top and the default one is the current month
        let period = app.buttons["reports.period.lastMonth"]
        XCTAssertTrue(period.waitForExistence(timeout: 10), "the period picker is missing")

        // `DebugSeeder` seeds relative to today, so on the first days of a month the
        // current month only holds a part of it. Widen the period so the test checks
        // the grouping instead of the day it happens to run on.
        app.buttons["reports.period.lastThreeMonths"].tap()

        // the seeded operations are grouped by all three dimensions by default:
        // the top level is the categories, biggest first, so the salary is the
        // header that is on screen without scrolling
        XCTAssertTrue(
            app.staticTexts["Salary"].waitForExistence(timeout: 10),
            "the operations are not grouped by category"
        )
        let categoryGroup = app.descendants(matching: .any).matching(identifier: "reports.group.category")
        XCTAssertTrue(
            categoryGroup.firstMatch.waitForExistence(timeout: 10),
            "the category level is not on screen to be switched off"
        )

        // switching the grouping off leaves the accounts as the only level
        app.buttons["reports.grouping.category"].tap()
        app.buttons["reports.grouping.user"].tap()

        XCTAssertTrue(
            app.staticTexts["Main account"].waitForExistence(timeout: 10),
            "switching the grouping off did not fall through to the accounts"
        )
        XCTAssertEqual(
            categoryGroup.count, 0, "the category level is still on screen"
        )
        let accountGroup = app.descendants(matching: .any).matching(identifier: "reports.group.account")
        XCTAssertGreaterThan(accountGroup.count, 0, "the accounts are not the only level left")
    }

    @MainActor
    func testAPeriodWithoutOperationsShowsTheEmptyState() throws {
        let app = launch()

        app.tabBars.buttons["Statistics"].tap()

        let open = app.buttons["statistics.reports"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "the Statistics tab offers no way into the reports")
        open.tap()

        XCTAssertTrue(
            app.buttons["reports.period.previousYear"].waitForExistence(timeout: 10),
            "the period picker is missing"
        )
        app.buttons["reports.period.previousYear"].tap()

        // the demo data only covers the last months, so a year back is empty
        XCTAssertTrue(
            app.staticTexts["No operations"].waitForExistence(timeout: 10),
            "an empty period shows no empty state"
        )
    }

    @MainActor
    func testChoosingAMemberLimitsTheReportToThatMember() throws {
        let app = launch()

        app.tabBars.buttons["Statistics"].tap()

        let open = app.buttons["statistics.reports"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "the Statistics tab offers no way into the reports")
        open.tap()

        // The seeded operations spread over the last months, so the current month
        // alone is not guaranteed to hold the ones asserted below.
        XCTAssertTrue(
            app.buttons["reports.period.lastThreeMonths"].waitForExistence(timeout: 10),
            "the period picker is missing"
        )
        app.buttons["reports.period.lastThreeMonths"].tap()

        // the report opens on everyone: the top group of the whole family is the
        // salary of Michael, and it is the biggest category so it is the first header
        let filter = app.buttons["reports.user"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10), "the member filter is missing")
        XCTAssertTrue(
            app.staticTexts["Salary"].waitForExistence(timeout: 10),
            "the report lists nothing before the filter is used"
        )

        // Anna owns the groceries, the salary is Michael's alone
        filter.tap()
        let anna = app.buttons["Anna"].firstMatch
        XCTAssertTrue(anna.waitForExistence(timeout: 10), "the member is not offered by the filter")
        anna.tap()

        // the filter keeps its place above the list
        XCTAssertTrue(filter.exists, "the member filter collapsed after choosing a member")
        XCTAssertTrue(
            app.staticTexts["Anna"].exists,
            "the filter does not show the chosen member"
        )
        // a report that still opens on the salary is not limited to Anna
        XCTAssertFalse(
            app.staticTexts["Salary"].exists,
            "the group of another member survived the filter"
        )
        // her own operations are further down the shortened list
        XCTAssertTrue(
            reveal("Groceries", in: app),
            "choosing a member dropped her own operations"
        )
    }

    /// Scrolls the list until the row is part of the hierarchy.
    ///
    /// The rows below the screen are not realized, so a row further down the
    /// long report is invisible to the queries until it is scrolled into view.
    @MainActor
    private func reveal(_ text: String, in app: XCUIApplication, swipes: Int = 8) -> Bool {
        let element = app.staticTexts[text]
        if element.exists { return true }
        for _ in 0..<swipes {
            app.swipeUp()
            if element.exists { return true }
        }
        return false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-afina-demo-data", "-afina.interface.language", "en"]
        app.launch()

        XCTAssertTrue(
            app.tabBars.buttons["Statistics"].waitForExistence(timeout: 20),
            "the app did not start"
        )
        return app
    }
}

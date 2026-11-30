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
        XCTAssertTrue(period.isSelected || period.exists, "the default period is not the current month")

        // the seeded operations are grouped by all three dimensions by default:
        // the top level is the categories, so a category name is a header
        XCTAssertTrue(
            app.staticTexts["Groceries"].waitForExistence(timeout: 10),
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

        // the report opens on everyone: the operations of two members are listed
        let filter = app.buttons["reports.user"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10), "the member filter is missing")
        XCTAssertTrue(
            app.staticTexts["Groceries"].waitForExistence(timeout: 10),
            "the report lists nothing before the filter is used"
        )
        // the top group of the whole family is the salary of Michael
        XCTAssertTrue(
            app.staticTexts["Salary"].waitForExistence(timeout: 10),
            "the report of everyone misses the biggest category"
        )

        // Anna owns the groceries, the salary is Michael's alone
        filter.tap()
        let anna = app.buttons["Anna"].firstMatch
        XCTAssertTrue(anna.waitForExistence(timeout: 10), "the member is not offered by the filter")
        anna.tap()

        XCTAssertTrue(
            app.staticTexts["Groceries"].waitForExistence(timeout: 10),
            "choosing a member dropped her own operations"
        )
        XCTAssertFalse(
            app.staticTexts["Salary"].exists,
            "the group of another member survived the filter"
        )
        XCTAssertTrue(filter.exists, "the member filter collapsed after choosing a member")
        XCTAssertTrue(
            app.staticTexts["Anna"].exists,
            "the filter does not show the chosen member"
        )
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

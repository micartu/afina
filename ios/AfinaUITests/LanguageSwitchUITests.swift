//
//  LanguageSwitchUITests.swift
//  AfinaUITests
//

import XCTest

/// The interface language picker of the Statistics tab.
///
/// The app starts in Russian and is switched to English from the picker. Every
/// text has to follow in place: neither a relaunch (which would reset the tab
/// bar) nor leaving the Statistics tab is acceptable.
final class LanguageSwitchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSwitchingLanguageRebuildsTheInterfaceInPlace() throws {
        let app = XCUIApplication()
        // the demo data skips the login screen; the pick is a launch default
        app.launchArguments = ["-afina-demo-data", "-afina.interface.language", "ru"]
        app.launch()

        // the tab bar is built from plain strings, so it already proves the pick
        let statisticsTab = app.tabBars.buttons["Статистика"]
        XCTAssertTrue(statisticsTab.waitForExistence(timeout: 20), "the app did not start in Russian")
        statisticsTab.tap()

        // a `Form` realizes its cells lazily: the picker shows up after scrolling
        let picker = app.buttons["statistics.language"]
        for _ in 0 ..< 5 where !(picker.exists && picker.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(picker.exists && picker.isHittable, "the picker is missing from the Statistics tab")
        XCTAssertTrue(picker.label.contains("Русский"), "the picker does not show the stored pick")

        picker.tap()
        let english = app.buttons["English"]
        XCTAssertTrue(english.waitForExistence(timeout: 5), "the picker offers no English")
        english.tap()

        // everything below changed in place, on the same screen
        let backToRussianRow = app.buttons["statistics.language"]
        let predicate = NSPredicate(format: "label CONTAINS 'English'")
        let switched = XCTNSPredicateExpectation(predicate: predicate, object: backToRussianRow)
        XCTAssertEqual(XCTWaiter().wait(for: [switched], timeout: 5), .completed, "the picker did not switch")

        XCTAssertEqual(app.buttons["statistics.logout"].label, "Sign out")
        XCTAssertTrue(app.navigationBars["Statistics"].exists, "the tab title stayed Russian")
        XCTAssertTrue(app.tabBars.buttons["Statistics"].isSelected, "the switch left the Statistics tab")
        XCTAssertFalse(app.tabBars.buttons["Статистика"].exists, "the Russian tab title is still around")
    }
}

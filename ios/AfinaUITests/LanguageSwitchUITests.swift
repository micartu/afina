//
//  LanguageSwitchUITests.swift
//  AfinaUITests
//

import XCTest

/// The interface language picker of the Settings tab.
///
/// The app starts in Russian and is switched to English from the picker. Every
/// text has to follow in place: neither a relaunch (which would reset the tab
/// bar) nor leaving the Settings tab is acceptable.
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
        let settingsTab = app.tabBars.buttons["Настройки"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 20), "the app did not start in Russian")
        settingsTab.tap()

        // a `Form` realizes its cells lazily: the picker shows up after scrolling
        let picker = app.buttons["settings.language"]
        for _ in 0 ..< 5 where !(picker.exists && picker.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(picker.exists && picker.isHittable, "the picker is missing from the Settings tab")
        XCTAssertTrue(picker.label.contains("Русский"), "the picker does not show the stored pick")

        picker.tap()
        let english = app.buttons["English"]
        XCTAssertTrue(english.waitForExistence(timeout: 5), "the picker offers no English")
        english.tap()

        // everything below changed in place, on the same screen
        let backToEnglishRow = app.buttons["settings.language"]
        let predicate = NSPredicate(format: "label CONTAINS 'English'")
        let switched = XCTNSPredicateExpectation(predicate: predicate, object: backToEnglishRow)
        XCTAssertEqual(XCTWaiter().wait(for: [switched], timeout: 5), .completed, "the picker did not switch")

        XCTAssertTrue(app.navigationBars["Settings"].exists, "the tab title stayed Russian")
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected, "the switch left the Settings tab")
        XCTAssertFalse(app.tabBars.buttons["Настройки"].exists, "the Russian tab title is still around")
    }
}
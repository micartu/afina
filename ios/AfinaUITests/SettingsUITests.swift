//
//  SettingsUITests.swift
//  AfinaUITests
//

import XCTest

/// The account part of the Settings tab.
///
/// The signed in user and the sign-out button used to sit at the bottom of the
/// Statistics tab; they moved to Settings together with the sync options. The
/// test proves both halves of that move: Statistics no longer offers the
/// sign-out, and the one in Settings actually drops the session.
final class SettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSignOutLivesInTheSettingsTab() throws {
        let app = XCUIApplication()
        // the demo data skips the login screen; the language pick is a launch default
        app.launchArguments = ["-afina-demo-data", "-afina.interface.language", "en"]
        app.launch()

        let statisticsTab = app.tabBars.buttons["Statistics"]
        XCTAssertTrue(statisticsTab.waitForExistence(timeout: 20), "the app did not start")
        statisticsTab.tap()

        // the reporting tab keeps the cache numbers, not the session controls
        XCTAssertFalse(app.buttons["Sign out"].exists, "the sign-out is still on the Statistics tab")
        XCTAssertFalse(app.staticTexts["Signed in as"].exists, "the user name is still on the Statistics tab")

        app.tabBars.buttons["Settings"].tap()

        // the account card is the first section of the form, so no scrolling here
        let logout = app.buttons["settings.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 10), "the sign-out is missing from the Settings tab")
        XCTAssertTrue(logout.isHittable, "the sign-out is not reachable")

        logout.tap()

        // a destructive action asks first
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "the confirmation alert did not show up")
        XCTAssertTrue(
            alert.staticTexts["Sign out?"].exists,
            "the alert does not confirm the sign-out"
        )

        alert.buttons["Sign out"].tap()

        // the session is gone: the root drops the tab bar for the login screen
        XCTAssertTrue(
            app.buttons["login.submit"].waitForExistence(timeout: 10),
            "the app did not return to the login screen"
        )
        XCTAssertFalse(app.tabBars.firstMatch.exists, "the tab bar is still on screen")
    }

    /// The import of a statement starts from Settings: a bank picker and the
    /// button which opens the file browser.
    @MainActor
    func testTheImportSectionLivesInTheSettingsTab() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-afina-demo-data", "-afina.interface.language", "en"]
        app.launch()

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 20), "the app did not start")
        settingsTab.tap()

        let importButton = app.buttons["settings.importData"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 10), "the import button is missing from the Settings tab")

        // the section sits at the bottom of the form, so it is scrolled into view
        app.swipeUp()
        XCTAssertTrue(importButton.waitForExistence(timeout: 5), "the import button is not on screen")
        XCTAssertTrue(importButton.isHittable, "the import button is not reachable")
        XCTAssertTrue(importButton.label.contains("Import statement"), "the import button has no title: \(importButton.label)")

        // the picker starts with the single supported bank
        let provider = app.buttons["settings.importProvider"]
        XCTAssertTrue(provider.waitForExistence(timeout: 5), "the bank picker is missing")
        XCTAssertTrue(provider.label.contains("Bank") || provider.label.contains("Sber"), "the bank picker has no title: \(provider.label)")
    }
}
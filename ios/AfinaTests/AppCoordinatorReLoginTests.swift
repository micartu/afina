//
//  AppCoordinatorReLoginTests.swift
//  AfinaTests
//
//  A dead session must put the login screen back on top of the app.
//

@testable import Afina
import XCTest

final class AppCoordinatorReLoginTests: XCTestCase {
    @MainActor
    func testSessionExpiryPresentsTheReLoginFlow() {
        let coordinator = AppCoordinator(component: AppComponent())
        // a re-login only makes sense once the user is past the first sign-in
        coordinator.skipLoginForTesting()

        XCTAssertFalse(coordinator.isReLoginPresented, "nothing is shown before the session dies")

        coordinator.expireSessionForTesting()

        XCTAssertTrue(coordinator.isReLoginPresented, "the login screen should cover the app")
    }

    @MainActor
    func testTheFirstSignInHasNoReLogin() {
        // the very first screen already is the login: covering it again is noise
        let coordinator = AppCoordinator(component: AppComponent())

        coordinator.expireSessionForTesting()

        XCTAssertFalse(coordinator.isReLoginPresented)
    }

    @MainActor
    func testDismissingTheReLoginKeepsTheAppUsable() {
        let coordinator = AppCoordinator(component: AppComponent())
        coordinator.skipLoginForTesting()
        coordinator.expireSessionForTesting()

        coordinator.dismissReLoginForTesting()

        // cached data stays readable, the user simply postponed signing in
        XCTAssertFalse(coordinator.isReLoginPresented)
        XCTAssertFalse(coordinator.isOnboarding)
    }

    @MainActor
    func testTheReLoginIsPresentedOnlyOnce() {
        let coordinator = AppCoordinator(component: AppComponent())
        coordinator.skipLoginForTesting()

        coordinator.expireSessionForTesting()
        let first = coordinator.reLoginForTesting
        coordinator.expireSessionForTesting()

        // several 401s arrive at once: they must not stack login screens
        XCTAssertTrue(first === coordinator.reLoginForTesting)
    }
}

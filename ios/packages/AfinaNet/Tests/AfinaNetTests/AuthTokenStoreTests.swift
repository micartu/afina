//
//  AuthTokenStoreTests.swift
//  AfinaNetTests
//

import AfinaNet
import KeyValueStorage
import XCTest

final class AuthTokenStoreTests: XCTestCase {
    private var storage: KeyValueStorageService!
    private var suffix: String!

    override func setUp() {
        super.setUp()
        storage = KeyValueStorage.default
        suffix = "test.\(UUID().uuidString)."
    }

    override func tearDown() {
        DefaultAuthTokenStore(storage: storage, prefix: suffix).clear()
        super.tearDown()
    }

    func testTokenSurvivesANewStoreInstance() throws {
        let token = AuthToken(
            accessToken: "access-1",
            refreshToken: "refresh-1",
            tokenType: "Bearer",
            expiresAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        DefaultAuthTokenStore(storage: storage, prefix: suffix).token = token

        let restored = DefaultAuthTokenStore(storage: storage, prefix: suffix).token

        XCTAssertEqual(restored, token)
    }

    func testUserSurvivesANewStoreInstance() {
        let user = LoggedInUser(login: "dmitry", email: "d@x.dev", name: "Dmitry")
        DefaultAuthTokenStore(storage: storage, prefix: suffix).user = user

        XCTAssertEqual(DefaultAuthTokenStore(storage: storage, prefix: suffix).user, user)
    }

    func testClearForgetsBoth() {
        let store = DefaultAuthTokenStore(storage: storage, prefix: suffix)
        store.token = AuthToken(accessToken: "a", refreshToken: "r", tokenType: "Bearer", expiresAt: nil)
        store.user = LoggedInUser(login: "dmitry", email: nil, name: nil)

        store.clear()

        XCTAssertNil(store.token)
        XCTAssertNil(store.user)
    }

    func testEmptyStoreHasNoSession() {
        let store = DefaultAuthTokenStore(storage: storage, prefix: suffix)
        XCTAssertNil(store.token)
        XCTAssertNil(store.user)
    }
}

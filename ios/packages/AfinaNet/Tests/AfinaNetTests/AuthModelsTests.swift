//
//  AuthModelsTests.swift
//  AfinaNetTests
//

@testable import AfinaNet
import XCTest

final class AuthModelsTests: XCTestCase {
    // MARK: configuration

    func testTokenAndUserInfoURLsFollowTheRealm() {
        let config = ApiServiceConfiguration.local

        XCTAssertEqual(
            config.tokenURL.absoluteString,
            "http://localhost:8080/realms/afinapp/protocol/openid-connect/token"
        )
        XCTAssertEqual(
            config.userInfoURL.absoluteString,
            "http://localhost:8080/realms/afinapp/protocol/openid-connect/userinfo"
        )
    }

    func testUrlsFollowACustomRealm() {
        let config = ApiServiceConfiguration(
            keycloakURL: URL(string: "https://auth.example.com")!,
            realm: "prod",
            clientId: "app",
            clientSecret: "s",
            apiBaseURL: URL(string: "https://api.example.com")!
        )

        XCTAssertEqual(
            config.tokenURL.absoluteString,
            "https://auth.example.com/realms/prod/protocol/openid-connect/token"
        )
    }

    // MARK: token

    func testTokenWithoutExpiryIsAlwaysValid() {
        let token = AuthToken(accessToken: "a", refreshToken: "r", tokenType: "Bearer", expiresAt: nil)
        XCTAssertTrue(token.isValid())
    }

    func testTokenExpiringSoonIsNotValid() {
        let token = AuthToken(
            accessToken: "a",
            refreshToken: "r",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(5)
        )
        XCTAssertFalse(token.isValid(leeway: 30))
        XCTAssertTrue(token.isValid(leeway: 1))
    }

    func testExpiredTokenIsNotValid() {
        let token = AuthToken(
            accessToken: "a",
            refreshToken: "r",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(-60)
        )
        XCTAssertFalse(token.isValid())
    }

    // MARK: decoding

    func testTokenResponseDecodesIntoAStoredToken() throws {
        let json = #"{"access_token":"a","refresh_token":"r","expires_in":300,"token_type":"Bearer"}"#
        let decoded = try JSONDecoder().decode(TokenResponse.self, from: Data(json.utf8))

        let token = decoded.asToken
        XCTAssertEqual(token.accessToken, "a")
        XCTAssertEqual(token.refreshToken, "r")
        XCTAssertEqual(token.tokenType, "Bearer")
        let expiresAt = try XCTUnwrap(token.expiresAt)
        XCTAssertEqual(expiresAt.timeIntervalSinceNow, 300, accuracy: 5)
    }

    func testUserInfoResponseMapsToLoggedInUser() throws {
        let json = #"{"preferred_username":"dmitry","email":"d@x.dev","name":"Dmitry K"}"#
        let decoded = try JSONDecoder().decode(UserInfoResponse.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.asUser, LoggedInUser(login: "dmitry", email: "d@x.dev", name: "Dmitry K"))
    }

    func testUserInfoWithoutUsernameFallsBackToEmail() throws {
        let decoded = try JSONDecoder().decode(UserInfoResponse.self, from: Data(#"{"email":"d@x.dev"}"#.utf8))
        XCTAssertEqual(decoded.asUser.login, "d@x.dev")
        XCTAssertNil(decoded.asUser.name)
    }

    func testUserInfoWithoutAnyIdentifierFallsBackToAGenericName() throws {
        let decoded = try JSONDecoder().decode(UserInfoResponse.self, from: Data("{}".utf8))
        XCTAssertEqual(decoded.asUser.login, "user")
    }

    func testKeycloakErrorDescribesItself() throws {
        let json = #"{"error":"invalid_grant","error_description":"Invalid user credentials"}"#
        let decoded = try JSONDecoder().decode(KeycloakErrorResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.errorDescription, "Invalid user credentials")
    }
}

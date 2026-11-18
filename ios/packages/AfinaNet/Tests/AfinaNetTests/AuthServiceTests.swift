//
//  AuthServiceTests.swift
//  AfinaNetTests
//

@testable import AfinaNet
import XCTest

final class AuthServiceTests: XCTestCase {
    private var store: InMemoryAuthTokenStore!
    private var service: AuthService!

    private let config = ApiServiceConfiguration(
        keycloakURL: URL(string: "http://localhost:8080")!,
        realm: "afinapp",
        clientId: "apiservice",
        clientSecret: "",
        apiBaseURL: URL(string: "http://localhost:5455")!
    )

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        store = InMemoryAuthTokenStore()
        service = AuthService(config: config, store: store, session: StubURLProtocol.makeSession())
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: login

    func testLoginStoresTokensAndUser() throws {
        // given: the token endpoint answers, then the user info endpoint
        let token = try XCTUnwrap(tokenPayload())
        var calls = 0
        StubURLProtocol.register { _ in
            calls += 1
            return calls == 1
                ? .init(statusCode: 200, body: token)
                : .init(statusCode: 200, body: Data(#"{"preferred_username":"dmitry","email":"d@x.dev","name":"Dmitry"}"#.utf8))
        }

        // when
        let user = try login()

        // then
        XCTAssertEqual(user.login, "dmitry")
        XCTAssertEqual(user.email, "d@x.dev")
        XCTAssertEqual(store.token?.accessToken, "access-1")
        XCTAssertEqual(store.token?.refreshToken, "refresh-1")
        XCTAssertEqual(service.tokenForRequests(), "access-1")
        XCTAssertTrue(service.hasSession)
        XCTAssertNotNil(service.restore())
        XCTAssertEqual(service.currentUser?.login, "dmitry")
    }

    func testLoginSendsPasswordGrantWithClientId() throws {
        let token = try XCTUnwrap(tokenPayload())
        var calls = 0
        StubURLProtocol.register { _ in
            calls += 1
            return .init(statusCode: 200, body: calls == 1 ? token : Data(#"{"preferred_username":"dmitry"}"#.utf8))
        }

        _ = try login()

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:8080/realms/afinapp/protocol/openid-connect/token")
        let body = try XCTUnwrap(StubURLProtocol.body(of: request))
        XCTAssertTrue(body.contains("grant_type=password"))
        XCTAssertTrue(body.contains("client_id=apiservice"))
        XCTAssertTrue(body.contains("username=dmitry"))
        XCTAssertTrue(body.contains("password=secret"))
        // an empty client secret is not sent and no Basic header is attached
        XCTAssertFalse(body.contains("client_secret"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testLoginAsksUserInfoWithBearerToken() throws {
        // `AuthService.login` sets the token before loading the user, so the second call
        // has to carry the bearer header
        let token = try XCTUnwrap(tokenPayload())
        var calls = 0
        StubURLProtocol.register { _ in
            calls += 1
            return .init(statusCode: 200, body: calls == 1 ? token : Data(#"{"preferred_username":"dmitry"}"#.utf8))
        }

        _ = try login()

        XCTAssertEqual(StubURLProtocol.requests.count, 2)
        let userInfo = StubURLProtocol.requests[1]
        XCTAssertEqual(userInfo.url?.absoluteString, "http://localhost:8080/realms/afinapp/protocol/openid-connect/userinfo")
        XCTAssertEqual(userInfo.value(forHTTPHeaderField: "Authorization"), "Bearer access-1")
    }

    func testLoginFailsWhenTokenEndpointRejectsCredentials() {
        StubURLProtocol.register(json: #"{"error":"invalid_grant","error_description":"Invalid user credentials"}"#, statusCode: 401)

        let expectation = expectation(description: "login fails")
        service.login(login: "dmitry", password: "wrong") { result in
            guard case let .failure(error) = result else {
                XCTFail("login should have failed")
                expectation.fulfill()
                return
            }
            XCTAssertTrue("\(error)".contains("Invalid user credentials"), "\(error)")
            XCTAssertNil(self.store.token)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    func testLoginFallsBackToGenericUserNameWhenUserInfoIsMissing() throws {
        let token = try XCTUnwrap(tokenPayload())
        var calls = 0
        StubURLProtocol.register { _ in
            calls += 1
            return calls == 1 ? .init(statusCode: 200, body: token) : .init(statusCode: 200, body: Data("{}".utf8))
        }

        let user = try login()
        XCTAssertEqual(user.login, "user")
    }

    // MARK: session

    func testLogoutClearsTheSession() {
        store.token = AuthToken(accessToken: "a", refreshToken: "r", tokenType: "Bearer", expiresAt: nil)
        store.user = LoggedInUser(login: "dmitry", email: nil, name: nil)

        service.logout()

        XCTAssertFalse(service.hasSession)
        XCTAssertNil(service.currentUser)
        XCTAssertNil(service.restore())
        XCTAssertNil(service.tokenForRequests())
    }

    func testRestoreWithoutTokenReturnsNil() {
        XCTAssertNil(service.restore())
        XCTAssertFalse(service.hasSession)
    }

    // MARK: refresh

    func testRefreshReplacesTheAccessToken() {
        store.token = AuthToken(accessToken: "old", refreshToken: "refresh-1", tokenType: "Bearer", expiresAt: nil)
        StubURLProtocol.register(json: #"{"access_token":"fresh","expires_in":300,"token_type":"Bearer"}"#)

        let expectation = expectation(description: "refreshed")
        service.refresh { error in
            XCTAssertNil(error)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)

        XCTAssertEqual(store.token?.accessToken, "fresh")
        // the old refresh token is kept when the server does not rotate it
        XCTAssertEqual(store.token?.refreshToken, "refresh-1")
    }

    func testRefreshSendsTheRefreshGrant() throws {
        store.token = AuthToken(accessToken: "old", refreshToken: "refresh-1", tokenType: "Bearer", expiresAt: nil)
        StubURLProtocol.register(json: #"{"access_token":"fresh"}"#)

        let expectation = expectation(description: "refreshed")
        service.refresh { _ in expectation.fulfill() }
        wait(for: [expectation], timeout: 1)

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        let body = try XCTUnwrap(StubURLProtocol.body(of: request))
        XCTAssertTrue(body.contains("grant_type=refresh_token"))
        XCTAssertTrue(body.contains("refresh_token=refresh-1"))
    }

    func testRefreshFailsWithoutARefreshToken() {
        store.token = AuthToken(accessToken: "old", refreshToken: nil, tokenType: "Bearer", expiresAt: nil)

        let expectation = expectation(description: "refresh fails")
        service.refresh { error in
            XCTAssertNotNil(error)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
        // the session is unusable, the user has to sign in again
        XCTAssertNil(store.token)
    }

    func testRefreshFailsWhenServerIsUnhappy() {
        store.token = AuthToken(accessToken: "old", refreshToken: "refresh-1", tokenType: "Bearer", expiresAt: nil)
        StubURLProtocol.register(json: #"{"error":"invalid_grant"}"#, statusCode: 400)

        let expectation = expectation(description: "refresh fails")
        service.refresh { error in
            XCTAssertNotNil(error)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
        // the rejected refresh token is dropped, only a new password helps
        XCTAssertNil(store.token)
    }

    // MARK: transport

    func testSendTreats204AsAnEmptySuccess() {
        StubURLProtocol.register(statusCode: 204, body: Data())

        let expectation = expectation(description: "sent")
        service.send(URLRequest(url: URL(string: "http://localhost:5455/api/accounts")!)) { result in
            XCTAssertNotNil(try? result.get())
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    func testSendReportsServerErrors() {
        StubURLProtocol.register(json: #"{"error_description":"boom"}"#, statusCode: 500)

        let expectation = expectation(description: "error")
        service.send(URLRequest(url: URL(string: "http://localhost:5455/api/accounts")!)) { result in
            guard case let .failure(error) = result else {
                XCTFail("expected failure")
                expectation.fulfill()
                return
            }
            XCTAssertTrue("\(error)".contains("500"), "\(error)")
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    // MARK: helpers

    private func tokenPayload() -> Data? {
        Data(#"{"access_token":"access-1","refresh_token":"refresh-1","expires_in":300,"token_type":"Bearer"}"#.utf8)
    }

    private func login() throws -> LoggedInUser {
        let expectation = expectation(description: "logged in")
        var received: Result<LoggedInUser, Error>?
        service.login(login: "dmitry", password: "secret") { result in
            received = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
        return try XCTUnwrap(received).get()
    }
}

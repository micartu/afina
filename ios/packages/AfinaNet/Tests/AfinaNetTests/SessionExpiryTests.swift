//
//  SessionExpiryTests.swift
//  AfinaNetTests
//
//  A stored session that cannot be refreshed must be reported to the app so it
//  can ask for the password again instead of failing every request silently.
//

@testable import AfinaNet
import XCTest

final class SessionExpiryTests: XCTestCase {
    private var store: InMemoryAuthTokenStore!
    private var notifications: NotificationCenter!
    private var service: AuthService!
    private var expirations = 0
    private var token: NSObjectProtocol!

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
        notifications = NotificationCenter()
        expirations = 0
        service = AuthService(
            config: config,
            store: store,
            session: StubURLProtocol.makeSession(),
            notificationCenter: notifications
        )
        token = notifications.addObserver(
            forName: AuthService.sessionExpiredNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.expirations += 1
        }
    }

    override func tearDown() {
        if let token { notifications.removeObserver(token) }
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testRefreshWithoutRefreshTokenReportsTheExpiredSession() {
        store.token = AuthToken(accessToken: "old", refreshToken: nil, tokenType: "Bearer", expiresAt: nil)
        store.user = LoggedInUser(login: "dmitry", email: nil, name: "Dmitry")

        let expectation = expectation(description: "refresh fails")
        service.refresh { error in
            XCTAssertNotNil(error)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)

        // the app needs the password again, so the unusable tokens are dropped
        XCTAssertEqual(expirations, 1)
        XCTAssertNil(store.token)
        XCTAssertNil(store.user)
    }

    func testRejectedRefreshTokenReportsTheExpiredSession() {
        store.token = AuthToken(accessToken: "old", refreshToken: "refresh-1", tokenType: "Bearer", expiresAt: nil)
        StubURLProtocol.register(json: #"{"error":"invalid_grant"}"#, statusCode: 400)

        let expectation = expectation(description: "refresh fails")
        service.refresh { error in
            XCTAssertNotNil(error)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)

        XCTAssertEqual(expirations, 1)
        XCTAssertNil(store.token)
    }

    func testSuccessfulRefreshDoesNotReportAnExpiry() {
        store.token = AuthToken(accessToken: "old", refreshToken: "refresh-1", tokenType: "Bearer", expiresAt: nil)
        StubURLProtocol.register(json: #"{"access_token":"fresh","token_type":"Bearer"}"#)

        let expectation = expectation(description: "refreshed")
        service.refresh { error in
            XCTAssertNil(error)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)

        XCTAssertEqual(expirations, 0)
        XCTAssertEqual(store.token?.accessToken, "fresh")
    }

    func testExpiryIsReportedOnlyOnce() {
        store.token = AuthToken(accessToken: "old", refreshToken: nil, tokenType: "Bearer", expiresAt: nil)

        service.notifySessionExpired()
        service.notifySessionExpired()

        XCTAssertEqual(expirations, 1)
    }

    /// the reported symptom: a write with an expired access token returned a raw
    /// 401 and the login screen never appeared
    func testRejectedWriteWithADeadRefreshTokenReportsTheExpiredSession() {
        store.token = AuthToken(
            accessToken: "expired",
            refreshToken: "dead",
            tokenType: "Bearer",
            expiresAt: nil
        )
        // the write is rejected, and so is the refresh that follows
        StubURLProtocol.register { request in
            if request.url?.path.contains("protocol/openid-connect/token") == true {
                return StubURLProtocol.Stub(statusCode: 400, body: Data(#"{"error":"invalid_grant"}"#.utf8))
            }
            return StubURLProtocol.Stub(statusCode: 401, body: Data())
        }

        let api = FinanceApiService(
            config: config,
            auth: service,
            sessionManager: StubNetworkSessionManager()
        )
        let dto = TransactionDto(
            id: "t-1",
            accountId: "acc-1",
            categoryId: nil,
            actorUserId: nil,
            amount: -1,
            date: Date(),
            description: "Coffee",
            type: .expense,
            targetAccountId: nil
        )

        let expectation = expectation(description: "auth error")
        var reported: Error?
        api.updateTransaction(dto) { result in
            if case let .failure(error) = result { reported = error }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)

        XCTAssertTrue(reported is AuthError, "expected an AuthError, got \(String(describing: reported))")
        // the login screen depends on this notification
        XCTAssertEqual(expirations, 1)
    }

    func testRejectedApiCallReportsTheExpiredSession() {
        store.token = AuthToken(accessToken: "old", refreshToken: "refresh-1", tokenType: "Bearer", expiresAt: nil)
        StubURLProtocol.register(json: #"{"error":"unauthorized"}"#, statusCode: 401)

        let api = FinanceApiService(
            config: config,
            auth: service,
            sessionManager: StubNetworkSessionManager()
        )

        let expectation = expectation(description: "auth error")
        api.getAccounts { result in
            guard case AuthError.unauthorized = result.errorOrNil ?? AuthError.invalidResponse else {
                XCTFail("expected an auth error")
                expectation.fulfill()
                return
            }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)

        // the login screen has to come up: retrying with the same token cannot work
        XCTAssertEqual(expirations, 1)
    }
}

private extension Result {
    var errorOrNil: Error? {
        if case let .failure(error) = self { return error }
        return nil
    }
}

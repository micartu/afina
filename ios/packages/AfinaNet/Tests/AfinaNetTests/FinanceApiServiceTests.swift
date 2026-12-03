//
//  FinanceApiServiceTests.swift
//  AfinaNetTests
//

@testable import AfinaNet
import XCTest

final class FinanceApiServiceTests: XCTestCase {
    private var store: InMemoryAuthTokenStore!
    private var auth: AuthService!
    private var service: FinanceApiService!

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        store = InMemoryAuthTokenStore()
        store.token = AuthToken(
            accessToken: "access-1",
            refreshToken: "refresh-1",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(600)
        )
        auth = AuthService(
            config: .local,
            store: store,
            session: StubURLProtocol.makeSession()
        )
        service = FinanceApiService(
            config: .local,
            auth: auth,
            sessionManager: StubNetworkSessionManager()
        )
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: accounts

    func testGetAccountsDecodesTheResponse() throws {
        StubURLProtocol.register(json: """
        [{"id":"acc-1","familyId":"fam-1","name":"Main","type":0,"currency":"EUR","initialBalance":100}]
        """)

        let accounts = try awaitValue { self.service.getAccounts(completion: $0) }

        XCTAssertEqual(accounts.count, 1)
        XCTAssertEqual(accounts.first?.id, "acc-1")
        XCTAssertEqual(accounts.first?.name, "Main")
        XCTAssertEqual(accounts.first?.type, .checking)
        XCTAssertEqual(accounts.first?.currency, "EUR")
        XCTAssertEqual(accounts.first?.initialBalance, 100)
    }

    func testGetAccountsAsksTheApiServiceWithTheBearerToken() throws {
        StubURLProtocol.register(json: "[]")

        _ = try awaitValue { self.service.getAccounts(completion: $0) }

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/accounts")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer access-1")
    }

    func testEmptyAccountListDecodes() throws {
        StubURLProtocol.register(json: "[]")
        XCTAssertEqual(try awaitValue { self.service.getAccounts(completion: $0) }, [])
    }

    func testCreatingAnAccountPostsThePayload() throws {
        StubURLProtocol.register(json: """
        {"id":"acc-1","familyId":"fam-1","name":"Cash","type":2,"currency":"EUR","initialBalance":120}
        """, statusCode: 201)

        let saved = try awaitValue { self.service.createAccount(Self.accountDto(), completion: $0) }

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/accounts")
        XCTAssertEqual(request.httpMethod, "POST")
        let json = try XCTUnwrap(StubURLProtocol.body(of: request))
        XCTAssertTrue(json.contains("\"currency\":\"EUR\""), json)
        // the API service expects the numeric account kind
        XCTAssertTrue(json.contains("\"type\":2"), json)
        XCTAssertEqual(saved.currency, "EUR")
    }

    func testUpdatingAnAccountPutsThePayload() throws {
        StubURLProtocol.register(json: """
        {"id":"acc-1","familyId":"fam-1","name":"Cash","type":2,"currency":"USD","initialBalance":120}
        """)

        _ = try awaitValue { self.service.updateAccount(Self.accountDto(), completion: $0) }

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/accounts/acc-1")
        XCTAssertEqual(request.httpMethod, "PUT")
    }

    // MARK: transactions

    func testGetTransactionsDecodesTheResponse() throws {
        StubURLProtocol.register(json: """
        [{"id":"t-1","accountId":"acc-1","categoryId":null,"actorUserId":null,"amount":-12.5,
          "date":"2026-11-16T10:00:00Z","description":"Coffee","type":1,"targetAccountId":null}]
        """)

        let transactions = try awaitValue { self.service.getTransactions(completion: $0) }

        XCTAssertEqual(transactions.count, 1)
        XCTAssertEqual(transactions.first?.id, "t-1")
        XCTAssertEqual(transactions.first?.amount, -12.5)
        XCTAssertEqual(transactions.first?.description, "Coffee")
        XCTAssertEqual(transactions.first?.type, .expense)
    }

    func testGetTransactionsUsesTheTransactionsPath() throws {
        StubURLProtocol.register(json: "[]")

        _ = try awaitValue { self.service.getTransactions(completion: $0) }

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/transactions")
        XCTAssertEqual(request.httpMethod, "GET")
    }

    func testCreateTransactionPostsToTheCollection() throws {
        StubURLProtocol.register(json: """
        {"id":"t-1","accountId":"acc-1","categoryId":null,"actorUserId":null,"amount":-12.5,
         "date":"2026-11-16T10:00:00Z","description":"Coffee","type":1,"targetAccountId":null}
        """)

        let created = try awaitValue {
            self.service.createTransaction(Self.transactionDto(), completion: $0)
        }

        XCTAssertEqual(created.id, "t-1")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/transactions")
        XCTAssertEqual(request.httpMethod, "POST")
        let body = try XCTUnwrap(StubURLProtocol.body(of: request))
        XCTAssertTrue(body.contains("\"accountId\""), body)
        XCTAssertTrue(body.contains("\"description\""), body)
        XCTAssertTrue(body.contains("Coffee"), body)
        XCTAssertTrue(body.contains("\"type\":1"), body)
        // the device generated the id, so the record keeps it once stored
        XCTAssertTrue(body.contains("\"id\":\"t-1\""), body)
    }

    func testUpdateTransactionPutsToTheRecordPath() throws {
        StubURLProtocol.register(json: """
        {"id":"t-1","accountId":"acc-1","categoryId":null,"actorUserId":null,"amount":-20,
         "date":"2026-11-16T10:00:00Z","description":"Coffee","type":1,"targetAccountId":null}
        """)

        let updated = try awaitValue {
            self.service.updateTransaction(Self.transactionDto(), completion: $0)
        }

        XCTAssertEqual(updated.amount, -20)

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/transactions/t-1")
        XCTAssertEqual(request.httpMethod, "PUT")
    }

    func testDeleteTransactionSendsADelete() throws {
        StubURLProtocol.register(statusCode: 204, body: Data())

        _ = try awaitValue { self.service.deleteTransaction(id: "t-1", completion: $0) }

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/transactions/t-1")
        XCTAssertEqual(request.httpMethod, "DELETE")
    }

    func testDeletingAllDataSendsADeleteToTheDataPath() throws {
        StubURLProtocol.register(json: #"{"transactions":0,"holdings":0,"accounts":0,"categories":0,"members":0,"families":0}"#, statusCode: 200)

        try awaitValue { self.service.deleteAllData(completion: $0) }

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5455/api/data")
        XCTAssertEqual(request.httpMethod, "DELETE")
    }

    func testDeletingARecordTheServerDoesNotHaveSucceeds() throws {
        // the end state of a delete is "not present", so an already missing record is fine
        StubURLProtocol.register(statusCode: 404, body: Data("Not found".utf8))

        XCTAssertNoThrow(try awaitValue { self.service.deleteTransaction(id: "gone", completion: $0) })
    }

    func testUpdatingAMissingRecordStoresItInstead() throws {
        // a push that never reached the server leaves a local record the server does not
        // know; retrying the update would fail forever, so it is stored instead
        StubURLProtocol.register { request in
            if request.httpMethod == "PUT" {
                return StubURLProtocol.Stub(statusCode: 404, body: Data("Not found".utf8))
            }
            return StubURLProtocol.Stub(statusCode: 201, body: Data("""
            {"id":"t-1","accountId":"acc-1","categoryId":null,"actorUserId":null,"amount":-12.5,
             "date":"2026-11-16T10:00:00Z","description":"Coffee","type":1,"targetAccountId":null}
            """.utf8))
        }

        let saved = try awaitValue { self.service.updateTransaction(Self.transactionDto(), completion: $0) }

        XCTAssertEqual(saved.id, "t-1")
        let methods = StubURLProtocol.requests.map(\.httpMethod)
        XCTAssertEqual(methods, ["PUT", "POST"])
    }

    // MARK: errors

    func testUnauthorizedResponseBecomesAnAuthError() {
        StubURLProtocol.register(json: #"{"error":"unauthorized"}"#, statusCode: 401)

        let expectation = expectation(description: "auth error")
        service.getAccounts { result in
            guard case let .failure(error) = result else {
                XCTFail("expected failure")
                expectation.fulfill()
                return
            }
            // the app reacts by sending the user back to the login screen
            guard case AuthError.unauthorized = error else {
                XCTFail("expected an auth error, got \(error)")
                expectation.fulfill()
                return
            }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    func testServerErrorIsReported() {
        StubURLProtocol.register(json: "{}", statusCode: 500)

        let expectation = expectation(description: "error")
        service.getTransactions { result in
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

    func testMalformedPayloadIsReported() {
        StubURLProtocol.register(json: #"{"not":"a list"}"#)

        let expectation = expectation(description: "error")
        service.getAccounts { result in
            guard case .failure = result else {
                XCTFail("expected failure")
                expectation.fulfill()
                return
            }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)
    }

    // MARK: payload

    func testUpdatePayloadOmitsTheId() throws {
        let payload = Self.transactionDto().asRequestPayload(includeId: false)
        let data = try JSONEncoder().encode(payload)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))

        // the id is in the path of an update, not in the body
        XCTAssertFalse(json.contains("\"id\""), json)
        XCTAssertTrue(json.contains("\"accountId\":\"acc-1\""), json)
        // the API expects the numeric enum, not its name
        XCTAssertTrue(json.contains("\"type\":1"), json)
    }

    func testCreatePayloadCarriesTheDeviceId() throws {
        let payload = Self.transactionDto().asRequestPayload(includeId: true)
        let data = try JSONEncoder().encode(payload)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))

        XCTAssertTrue(json.contains("\"id\":\"t-1\""), json)
    }

    // MARK: helpers

    private static func accountDto() -> AccountDto {
        AccountDto(
            id: "acc-1",
            familyId: "fam-1",
            name: "Cash",
            type: .cash,
            currency: "EUR",
            initialBalance: 120
        )
    }

    private static func transactionDto() -> TransactionDto {
        TransactionDto(
            id: "t-1",
            accountId: "acc-1",
            categoryId: nil,
            actorUserId: nil,
            amount: -12.5,
            date: Date(timeIntervalSince1970: 1_760_000_000),
            description: "Coffee",
            type: .expense,
            targetAccountId: nil
        )
    }

    private func awaitValue<T>(
        _ call: (@escaping (Result<T, Error>) -> Void) -> Void,
        timeout: TimeInterval = 1
    ) throws -> T {
        let expectation = expectation(description: "result")
        var received: Result<T, Error>?
        call { result in
            received = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: timeout)
        return try XCTUnwrap(received).get()
    }
}

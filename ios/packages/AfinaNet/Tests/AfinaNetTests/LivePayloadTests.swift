
//
//  LivePayloadTests.swift
//  AfinaNetTests
//
//  Records copied verbatim from the running API service. They pin the wire format:
//  numeric enums and offset timestamps without fractional seconds.
//

@testable import AfinaNet
import XCTest

final class LivePayloadTests: XCTestCase {
    func testAccountsFromTheApiServiceDecode() throws {
        let json = #"""
        [{"id":"000f7fb2-8816-48e6-b6cc-dfcbe4f48246","familyId":"750ac290-071d-4f9c-a891-abf37c43d34d","name":"FinamIIS","type":0,"currency":"RUB","initialBalance":0},{"id":"124f5f00-b48e-432a-b3db-076ff8767d2e","familyId":"750ac290-071d-4f9c-a891-abf37c43d34d","name":"Business","type":0,"currency":"RUB","initialBalance":0}]
        """#
        let decoded: [AccountDto] = try ApiJSONResponseDecoder().decode(Data(json.utf8))
        XCTAssertEqual(decoded.count, 2)
        XCTAssertTrue(decoded.allSatisfy { $0.type == .checking })
        XCTAssertTrue(decoded.allSatisfy { $0.currency == "RUB" })
    }

    func testTransactionsFromTheApiServiceDecode() throws {
        let json = #"""
        [{"id":"0012d41c-8fad-44c1-9918-5329285ca4c7","accountId":"bbba7764-791b-4c5e-aa5d-686f8f5e6421","categoryId":"af65f98d-bce1-4fd2-8f77-e31a73458919","actorUserId":null,"amount":65.33,"date":"2022-03-16T23:34:07+03:00","description":"No project","type":0,"targetAccountId":null},{"id":"dc10e05c-c55f-4a40-88ef-030f90e91777","accountId":"16eb2048-9506-4eae-8bd1-a41807d8b10a","categoryId":"20ea5a22-24d4-4160-96ee-c3f7b9d5ccdd","actorUserId":null,"amount":-2.0,"date":"2026-11-01T13:00:00+03:00","description":"x · Z · Y","type":1,"targetAccountId":null},{"id":"004d98ef-ded4-40a4-a733-3afdbddfdc97","accountId":"bbba7764-791b-4c5e-aa5d-686f8f5e6421","categoryId":null,"actorUserId":null,"amount":373608.16,"date":"2021-06-13T15:19:33+03:00","description":"Tinkoff","type":2,"targetAccountId":"92ef4778-2d38-47b0-b77c-c3ff2c3ff8bf"}]
        """#
        let decoded: [TransactionDto] = try ApiJSONResponseDecoder().decode(Data(json.utf8))
        XCTAssertEqual(decoded.count, 3)
        // every transaction kind is represented
        XCTAssertEqual(Set(decoded.map(\.type)), [.income, .expense, .transfer])

        // 2026-11-01T13:00:00+03:00 == 2026-11-01 10:00 UTC
        let expense = try XCTUnwrap(decoded.first { $0.type == .expense })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: expense.date)
        XCTAssertEqual(parts.year, 2026)
        XCTAssertEqual(parts.month, 11)
        XCTAssertEqual(parts.day, 1)
        XCTAssertEqual(parts.hour, 10)

        // 2022-03-16T23:34:07+03:00 == 2022-03-16 20:34 UTC
        let income = try XCTUnwrap(decoded.first { $0.type == .income })
        let incomeParts = calendar.dateComponents([.year, .hour, .minute], from: income.date)
        XCTAssertEqual(incomeParts.year, 2022)
        XCTAssertEqual(incomeParts.hour, 20)
        XCTAssertEqual(incomeParts.minute, 34)
    }
}

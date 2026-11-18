//
//  ApiEnumMappingTests.swift
//  AfinaNetTests
//
//  The API service serialises its enums as ordinals. The numbers are part of the
//  contract, so both directions have to stay in sync with the server declarations.
//

@testable import AfinaNet
import XCTest

final class ApiEnumMappingTests: XCTestCase {
    func testAccountTypeOrdinalsMatchTheServer() throws {
        // AfinApp.Data.Entities.AccountType { Checking, Savings, Cash, CreditCard, Investment }
        let json = #"[0,1,2,3,4]"#
        let decoded = try JSONDecoder().decode([ApiAccountType].self, from: Data(json.utf8))
        XCTAssertEqual(decoded, [.checking, .savings, .cash, .creditCard, .investment])
        XCTAssertEqual(decoded.map(\.kindName), ["Checking", "Savings", "Cash", "CreditCard", "Investment"])
    }

    func testTransactionTypeOrdinalsMatchTheServer() throws {
        // AfinApp.Data.Entities.TransactionType { Income, Expense, Transfer }
        let json = #"[0,1,2]"#
        let decoded = try JSONDecoder().decode([ApiTransactionType].self, from: Data(json.utf8))
        XCTAssertEqual(decoded, [.income, .expense, .transfer])
        XCTAssertEqual(decoded.map(\.kindName), ["Income", "Expense", "Transfer"])
    }

    func testKindsRoundTripThroughTheirNames() {
        for kind in ApiAccountType.allCases {
            XCTAssertEqual(ApiAccountType(kindName: kind.kindName), kind)
        }
        for kind in ApiTransactionType.allCases {
            XCTAssertEqual(ApiTransactionType(kindName: kind.kindName), kind)
        }
        XCTAssertNil(ApiTransactionType(kindName: "Nonsense"))
    }

    func testTransactionPayloadEncodesTheOrdinal() throws {
        let dto = TransactionDto(
            id: "t-1",
            accountId: "acc-1",
            categoryId: nil,
            actorUserId: nil,
            amount: 100,
            date: Date(timeIntervalSince1970: 1_760_000_000),
            description: "Salary",
            type: .income,
            targetAccountId: nil
        )
        let data = try JSONEncoder().encode(dto.asRequestPayload())
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains("\"type\":0"), json)
    }

    func testRealisticAccountPayloadDecodes() throws {
        // a verbatim record from the running API service
        let json = #"""
        [{"id":"000f7fb2-8816-48e6-b6cc-dfcbe4f48246","familyId":"750ac290-071d-4f9c-a891-abf37c43d34d","name":"FinamIIS","type":0,"currency":"RUB","initialBalance":0}]
        """#
        let decoded: [AccountDto] = try ApiJSONResponseDecoder().decode(Data(json.utf8))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.type, .checking)
        XCTAssertEqual(decoded.first?.name, "FinamIIS")
    }
}

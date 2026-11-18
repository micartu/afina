//
//  EndpointBodyEncodingTests.swift
//  NetworkingTests
//
//  Request bodies are built through `Encodable` and then re-serialised with
//  `JSONSerialization`, so the intermediate encoder decides the wire format.
//

@testable import Networking
import NetworkingTestMocks
import XCTest

private struct DatablePayload: Encodable {
    let amount: Double
    let date: Date
}

final class EndpointBodyEncodingTests: XCTestCase {
    private func bodyJSON(for endpoint: Endpoint<Void>) throws -> [String: Any] {
        let request = try endpoint.urlRequest(with: NetworkConfigurableMock())
        let body = try XCTUnwrap(request.httpBody, "the request should carry a body")
        let object = try JSONSerialization.jsonObject(with: body)
        return try XCTUnwrap(object as? [String: Any])
    }

    func testDatesAreEncodedAsISO8601Strings() throws {
        // 2026-11-16T10:00:00Z
        let date = Date(timeIntervalSince1970: 1_763_376_000)
        let endpoint = Endpoint<Void>(
            path: "api/transactions",
            method: .put,
            bodyParametersEncodable: DatablePayload(amount: -2, date: date)
        )

        let json = try bodyJSON(for: endpoint)

        // a number would be read by the API service as a malformed timestamp
        let encoded = try XCTUnwrap(json["date"] as? String, "date should be a string, got \(String(describing: json["date"]))")
        XCTAssertTrue(encoded.contains("T"), encoded)
        XCTAssertTrue(encoded.hasSuffix("Z"), encoded)

        // and it has to be the same instant
        let formatter = ISO8601DateFormatter()
        let decoded = try XCTUnwrap(formatter.date(from: encoded))
        XCTAssertEqual(decoded.timeIntervalSince1970, date.timeIntervalSince1970, accuracy: 1)
    }

    func testOtherValuesKeepTheirJSONTypes() throws {
        let endpoint = Endpoint<Void>(
            path: "api/transactions",
            method: .post,
            bodyParametersEncodable: DatablePayload(amount: -2.5, date: Date())
        )

        let json = try bodyJSON(for: endpoint)

        XCTAssertEqual(json["amount"] as? Double, -2.5)
    }
}

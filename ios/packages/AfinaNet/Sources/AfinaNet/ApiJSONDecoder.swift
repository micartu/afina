//
//  ApiJSONDecoder.swift
//  AfinaNet
//

import Foundation
import Networking

/// Decodes API payloads. Timestamps are emitted by the .NET service as
/// ISO-8601 strings (`2026-11-16T10:00:00Z`), with fractional seconds present
/// only when the value has a non-zero sub-second part, so both forms are
/// accepted here.
public final class ApiJSONResponseDecoder: ResponseDecoder {
    private let decoder: JSONDecoder

    public init() {
        let decoder = JSONDecoder()
        let withFractionalSeconds = ISO8601DateFormatter()
        withFractionalSeconds.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]

        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = withFractionalSeconds.date(from: raw) ?? plain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Expected an ISO-8601 timestamp, got \(raw)"
            )
        }
        self.decoder = decoder
    }

    public func decode<T: Decodable>(_ data: Data) throws -> T {
        try decoder.decode(T.self, from: data)
    }
}

//
//  GeneralResponse.swift
//  FlowMain
//
//  Created by Michael Artuerhof on 17.02.2025.
//

public struct GeneralResponse<T: Codable>: Codable {
    public let response: T
    public let errors: [String]?

    public init(
        response: T,
        errors: [String]?
    ) {
        self.response = response
        self.errors = errors
    }
}

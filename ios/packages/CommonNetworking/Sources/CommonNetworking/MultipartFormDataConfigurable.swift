//
//  MultipartFormDataConfigurable.swift
//
//
//  Created by Ivan Lvov on 11.03.2024.
//

import Foundation

public protocol MultipartFormDataConfigurable {
    var genBoundary: String { get }
    func formDataHeaders(
        boundary: String,
        commonHeaders: [String: String]
    ) -> [String: String]
}

public extension MultipartFormDataConfigurable {
    var genBoundary: String {
        "Boundary-\(UUID().uuidString)"
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
    }

    func formDataHeaders(
        boundary: String,
        commonHeaders: [String: String]
    ) -> [String: String] {
        var headers = commonHeaders
        headers[Defaults.contentType] = "multipart/form-data; boundary=\(boundary)"
        return headers
    }
}

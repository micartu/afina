//
//  TokenDecoding.swift
//
//
//  Created by Michael Artuerhof on 02.04.2024.
//

import Foundation

public func decodeToken<T: Decodable>(_ token: String?) -> T? {
    let parts = (token ?? "").split(separator: ".")
    guard parts.count > 1,
          let payload = Data(
              base64Encoded: String(parts[1]) + String(repeating: "=", count: parts[1].count % 4)
          ),
          let token = try? JSONDecoder().decode(T.self, from: payload)
    else { return nil }
    return token
}

//
//  JSONDecodable.swift
//
//  Created by Michael Artuerhof on 29.05.21.
//  Copyright © 2021 Bork. All rights reserved.
//

import Foundation

public protocol JSONDecodable {}

public extension JSONDecodable {
    func decodeJSON<T: Decodable>(type: T.Type, from: Data?) -> T? {
        do {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let response = try decoder.decode(type.self, from: from ?? Data())
            return response
        } catch {
            print(">> json parsing error: \(error)")
            return nil
        }
    }
}

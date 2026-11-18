//
//  Encodable+Dict.swift
//
//
//  Created by Michael Artuerhof on 24.03.2023.
//

import Foundation

public typealias JSONDict = [String: Any]

public extension Encodable {
    func toDictionary() throws -> JSONDict? {
        let data = try JSONEncoder().encode(self)
        let jsonData = try JSONSerialization.jsonObject(with: data)
        return jsonData as? JSONDict
    }
}

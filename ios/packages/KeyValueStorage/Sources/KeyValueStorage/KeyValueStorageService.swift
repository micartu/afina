//
//  KeyValueStorageService.swift
//  Bork
//
//  Created by Michael Artuerhof on 27.01.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

public protocol KeyValueStorageService {
    func value<T: Codable>(forKey key: String) -> T?
    func setValue<T: Codable>(_ value: T?, forKey key: String)
    func sync()
}

public extension KeyValueStorageService {
    func makeContainer<T: Codable>(key: String = #function, def: T? = nil) -> KeyValueContainer<T> {
        KeyValueContainer(storage: self, key: key, defaultValue: def)
    }
}

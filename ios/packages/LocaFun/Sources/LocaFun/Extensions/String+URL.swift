//
//  String+URL.swift
//
//
//  Created by Alexey Vorobyov on 20.10.2023.
//

import Foundation

public extension String {
    var percentEncodedURL: URL? {
        URL(string: addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? self)
    }
}

//
//  Array+Chunked.swift
//
//
//  Created by Alexey Vorobyov on 15.09.2023.
//

import Foundation

public extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0 ..< Swift.min($0 + size, count)])
        }
    }
}

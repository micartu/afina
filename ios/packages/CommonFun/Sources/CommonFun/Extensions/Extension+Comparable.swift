//
//  Extension+Comparable.swift
//
//
//  Created by Alexey Vorobyov on 05.09.2022.
//

import Foundation

public extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        return min(max(self, limits.lowerBound), limits.upperBound)
    }
}

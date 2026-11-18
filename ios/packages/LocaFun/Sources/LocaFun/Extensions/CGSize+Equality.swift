//
//  CGSize+Equality.swift
//  Bork
//
//  Created by Michael Artuerhof on 27.04.2024.
//

import CoreGraphics

public extension CGSize {
    func isAlmostEqual(to other: CGSize) -> Bool {
        width.isAlmostEqual(to: other.width) &&
            height.isAlmostEqual(to: other.height)
    }

    func isAlmostEqual(to other: CGSize, error: CGFloat) -> Bool {
        width.isAlmostEqual(to: other.width, error: error) &&
            height.isAlmostEqual(to: other.height, error: error)
    }
}

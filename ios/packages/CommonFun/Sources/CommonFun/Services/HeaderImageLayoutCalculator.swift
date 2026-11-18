//
//  HeaderImageLayoutCalculator.swift
//  FlowMain
//
//  Created by Ivan Lvov on 29.04.2026.
//

import Foundation

import CoreGraphics

public enum HeaderImageLayoutCalculator {
    public static func position(boundsSize: CGSize, imageSize: CGSize) -> CGPoint {
        CGPoint(
            x: max((boundsSize.width - imageSize.width) * 0.5, 0),
            y: max((boundsSize.height - imageSize.height) * 0.5, 0)
        )
    }
}

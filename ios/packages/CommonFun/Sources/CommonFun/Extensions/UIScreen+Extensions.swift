//
//  UIScreen+Extensions.swift
//
//
//  Created by Alexey Vorobyov on 24.01.2023.
//

#if os(iOS)
import UIKit

public extension UIScreen {
    static let width = activeScreen.bounds.size.width
    static let height = activeScreen.bounds.size.height
    static let size = activeScreen.bounds.size
    static var deviceCornerRadius: CGFloat {
        main.value(forKey: "_displayCornerRadius") as? CGFloat ?? 0
    }
}

public extension UIScreen {
    static var activeScreen: UIScreen {
        UIDevice.activeScreen
    }
}
#endif
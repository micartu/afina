//
//  UIDevice+tiny.swift
//
//
//  Created by Evgeniy Smolyakov on 17.12.2021.
//

#if os(iOS) || os(xrOS)
import UIKit

public extension UIDevice {
    static var isTinyScreen: Bool {
        activeScreen.bounds.width <= 320
    }

    static var isWideDuo: Bool {
        UIDevice.current.userInterfaceIdiom == .phone &&
        UIDevice.activeScreen.bounds.width > 950
    }

    static var isDuoUnfolded: Bool {
        let bounds = UIDevice.activeScreen.bounds
        let ratio = bounds.height / bounds.width
        return UIDevice.current.userInterfaceIdiom == .phone &&
        (bounds.width > 950 || bounds.height > 950) && ratio < 1.3
    }
}
#endif

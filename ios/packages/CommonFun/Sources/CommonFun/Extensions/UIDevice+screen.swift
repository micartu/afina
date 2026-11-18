//
//  UIDevice+screen.swift
//  CommonFun
//
//  Created by Michael Artuerhof on 29.09.2026.
//

#if os(iOS) || os(xrOS)
import UIKit

public extension UIDevice {
    static var activeScreen: UIScreen {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
            .keyWindow?.windowScene?.screen ?? UIScreen.main
    }
}
#endif

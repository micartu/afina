//
//  Appearances.swift
//  Afina
//
//  Created by Michael Artuerhof on 15.11.2026.
//

import SwiftUI

final class Appearances {}

extension Appearances: AppDelegateProtocol {
    func initModule(
        application _: Application,
        options _: NSDictionary?
    ) -> Bool {
#if os(iOS) || os(xrOS)
        let barStyle = UINavigationBar.appearance()
        barStyle.isTranslucent = true
        barStyle.shadowImage = UIImage()
        barStyle.backgroundColor = .clear
        barStyle.tintColor = .white
        barStyle.titleTextAttributes = [
            NSAttributedString.Key.foregroundColor: UIColor.white,
            NSAttributedString.Key.font: UIFont(name: "Helvetica Neue", size: 22)!
        ]
        let barButtonStyle = UIBarButtonItem.appearance()
        let attributes = [
            NSAttributedString.Key.font: UIFont(name: "Helvetica-Bold", size: 11)!,
            NSAttributedString.Key.foregroundColor: UIColor.clear
        ]
        barButtonStyle.setTitleTextAttributes(attributes, for: .normal)
        barButtonStyle.setTitleTextAttributes(attributes, for: .highlighted)
#endif
        return true
    }
}

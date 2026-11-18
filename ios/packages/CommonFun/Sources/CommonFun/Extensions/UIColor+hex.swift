//
//  UIColor+hex.swift
//
//
//  Created by Alexey Vorobyov on 26.12.2022.
//

#if os(iOS) || os(xrOS)
import UIKit

public extension UIColor {
    convenience init?(hex: String) {
        let hex = String(hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .drop(while: { $0 == "#" })
        )
        let scanner = Scanner(string: hex)
        var hexNumber: UInt64 = 0

        guard let bits = hex.count == 8 ? 32 : hex.count == 6 ? 24 : nil,
              scanner.scanHexInt64(&hexNumber) else { return nil }

        let alpha = bits == 32 ? CGFloat(hexNumber & 0x0000_00FF) / 255 : 1
        if bits == 32 { hexNumber = hexNumber >> 8 }
        let red = CGFloat((hexNumber & 0xFF0000) >> 16) / 255
        let green = CGFloat((hexNumber & 0x00FF00) >> 8) / 255
        let blue = CGFloat((hexNumber & 0x0000FF) >> 0) / 255

        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}
#endif

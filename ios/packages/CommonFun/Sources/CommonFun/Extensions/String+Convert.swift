//
//  String+Convert.swift
//  Bork
//
//  Created by Michael Artuerhof on 29.05.21.
//  Copyright © 2021 Bork. All rights reserved.
//

import Foundation

public extension StringProtocol {
    var toDouble: Double {
        return Double(self) ?? 0.0
    }
}

public extension StringProtocol {
    var toInt: Int {
        return Int(self) ?? 0
    }
}

public extension StringProtocol {
    var toUInt: UInt {
        return UInt(self) ?? 0
    }
}

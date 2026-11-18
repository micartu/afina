//
//  String+CommaAppend.swift
//  CommonFun
//
//  Created by Michael Artuerhof on 23.04.2025.
//

import Foundation

public extension String {
    mutating func appendWithCommaIfNotEmpty(_ str: String?, separator: String = ",") {
        guard let str = str, !str.isEmpty else { return }
        if !self.isEmpty {
            self.append(separator)
        }
        self.append(str)
    }
}

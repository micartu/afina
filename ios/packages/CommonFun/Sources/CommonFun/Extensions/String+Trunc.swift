//
//  String+Trunc.swift
//
//
//  Created by Michael Artuerhof on 29.12.2022.
//

import Foundation

public extension String {
    func trunc(maxLength: Int, trailing: String = "") -> String {
        return (count > maxLength) ? prefix(maxLength) + trailing : self
    }
}

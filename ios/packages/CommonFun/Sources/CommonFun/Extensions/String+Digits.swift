//
//  String+Digits.swift
//
//
//  Created by Dmitrii Kl on 09.08.2022.
//

import Foundation

public extension RangeReplaceableCollection where Self: StringProtocol {
    var digits: Self { filter(\.isWholeNumber) }
}

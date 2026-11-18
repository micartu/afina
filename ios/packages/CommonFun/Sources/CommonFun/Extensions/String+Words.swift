//
//  String+Words.swift
//
//
//  Created by Dmitrii Kl on 27.04.2022.
//

import Foundation

public extension StringProtocol {
    var words: [SubSequence] {
        return split { !$0.isLetter }
    }
}

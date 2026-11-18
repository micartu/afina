//
//  String+CapitalizingFirstLetter.swift
//
//
//  Created by Dmitrii Kl on 15.07.2022.
//

import Foundation

public extension String {
    func capitalizingFirstLetter(shouldLowercaseRest: Bool = true) -> String {
        guard !isEmpty else { return self }
        let firstLetter = prefix(1).uppercased()
        let rest = shouldLowercaseRest ? dropFirst().lowercased() : String(dropFirst())
        return firstLetter + rest
    }

    mutating func capitalizeFirstLetter(shouldLowercaseRest: Bool = true) {
        self = capitalizingFirstLetter(shouldLowercaseRest: shouldLowercaseRest)
    }
}

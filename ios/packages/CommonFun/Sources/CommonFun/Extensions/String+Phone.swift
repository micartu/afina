//
//  String+Phone.swift
//
//
//  Created by Michael Artuerhof on 20.11.2022.
//

import Foundation

public extension String {
    func applyPatternOnNumbers(
        pattern: String? = nil,
        replacementCharacter: Character = "#"
    ) -> String {
        if isEmpty { return "" }
        let template: String
        if let pattern = pattern {
            template = pattern
        } else {
            let code = Const.phone.resolve(for: self)
            template = code.template
        }
        let pureNumber = replacingOccurrences(
            of: "[^0-9]",
            with: "",
            options: .regularExpression
        )
        var formatted = ""
        var indexInPure = 0
        for index in 0 ..< template.count {
            guard indexInPure < pureNumber.count
            else { return formatted }

            let patternIndex = String.Index(utf16Offset: index, in: template)
            let patternCharacter = template[patternIndex]

            if patternCharacter != replacementCharacter {
                formatted.append(patternCharacter)
            } else {
                let pureIndex = String.Index(utf16Offset: indexInPure, in: pureNumber)
                formatted.append(pureNumber[pureIndex])

                indexInPure += 1
            }
        }
        return formatted
    }
}

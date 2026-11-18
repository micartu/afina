//
//  MaskStringFormatter.swift
//
//
//  Created by Dmitrii Kl on 02.09.2022.
//

#if os(iOS) || os(xrOS)
import UIKit
#else
import AppKit
#endif

// swiftlint:disable all
public class MaskStringFormatter {
    /**
     *  x || X -> Any character
     *  c || C -> Alphabetic character
     *  n || N -> Numerical character
     */
    enum Token {
        static let anyCharUpper = "X"
        static let anyChar = "x"
        static let onlyCharUpper = "C"
        static let onlyChar = "c"
        static let onlyNumber = "N"
    }

    func format(string: String, oldString: String, mask: String) -> String {
        let stringUnformated = unformat(string: string, oldString: oldString, mask: mask)
        var newString = String()
        var counter = 0
        if stringUnformated.count == counter {
            return newString
        }
        for i in 0 ..< mask.count {
            var stringToAdd = ""
            let unicharFormatString = mask[i]
            let charFormatString = unicharFormatString
            let charFormatStringUpper = unicharFormatString.uppercased()
            let unicharString = stringUnformated[counter]
            let charString = unicharString
            let charStringUpper = unicharString.uppercased()
            if charFormatString == Token.anyChar {
                stringToAdd = charString
                counter += 1
            } else if charFormatString == Token.anyCharUpper {
                stringToAdd = charStringUpper
                counter += 1
            } else if charFormatString == Token.onlyCharUpper {
                counter += 1
                if charStringUpper.isChar() {
                    stringToAdd = charStringUpper
                }
            } else if charFormatString == Token.onlyChar {
                counter += 1
                if charString.isChar() {
                    stringToAdd = charString
                }
            } else if charFormatStringUpper == Token.onlyNumber {
                counter += 1
                if charString.isNumber() {
                    stringToAdd = charString
                }
            } else {
                stringToAdd = charFormatString
            }

            newString += stringToAdd
            if counter == stringUnformated.count {
                if i == mask.count - 2 {
                    let lastUnicharFormatString = mask[i + 1]
                    let lastCharFormatStringUpper = lastUnicharFormatString.uppercased()
                    let lasrCharControl = (!(lastCharFormatStringUpper == Token.onlyCharUpper) &&
                        !(lastCharFormatStringUpper == Token.onlyNumber) &&
                        !(lastCharFormatStringUpper == Token.anyCharUpper))
                    if lasrCharControl {
                        newString += lastUnicharFormatString
                    }
                }
                break
            }
        }
        return newString
    }

    func unformat(string: String, oldString: String, mask: String) -> String {
        var string: String = string
        var undefineChars = [String]()
        for i in 0 ..< mask.count {
            let unicharFormatString = mask[i]
            let charFormatString = unicharFormatString
            let charFormatStringUpper = unicharFormatString.uppercased()
            if !(charFormatStringUpper == Token.anyCharUpper) &&
                !(charFormatStringUpper == Token.onlyCharUpper) &&
                !(charFormatStringUpper == Token.onlyNumber) {
                var control = false
                for i in 0 ..< undefineChars.count {
                    if undefineChars[i] == charFormatString {
                        control = true
                    }
                }
                if !control {
                    undefineChars.append(charFormatString)
                }
            }
        }
        if oldString.count - 1 == string.count {
            var changeCharIndex = 0
            for i in 0 ..< string.count {
                let unicharString = string[i]
                let charString = unicharString
                let unicharString2 = oldString[i]
                let charString2 = unicharString2
                if charString != charString2 {
                    changeCharIndex = i
                    break
                }
            }
            let changedUnicharString = oldString[changeCharIndex]
            let changedCharString = changedUnicharString
            var control = false
            for i in 0 ..< undefineChars.count {
                if changedCharString == undefineChars[i] {
                    control = true
                    break
                }
            }
            if control {
                var i = changeCharIndex - 1
                while i >= 0 {
                    let findUnicharString = oldString[i]
                    let findCharString = findUnicharString
                    var control2 = false
                    for j in 0 ..< undefineChars.count {
                        if findCharString == undefineChars[j] {
                            control2 = true
                            break
                        }
                    }
                    if !control2 {
                        string = (oldString as NSString).replacingCharacters(in: NSRange(location: i, length: 1), with: "")
                        break
                    }
                    i -= 1
                }
            }
        }
        for i in 0 ..< undefineChars.count {
            string = string.replacingOccurrences(of: undefineChars[i], with: "")
        }
        return string
    }
}

private extension String {
    subscript(i: Int) -> String {
        return self[i ..< i + 1]
    }

    subscript(r: Range<Int>) -> String {
        let range = Range(uncheckedBounds: (
            lower: max(0, min(count, r.lowerBound)),
            upper: min(count, max(0, r.upperBound))
        ))
        let start = index(startIndex, offsetBy: range.lowerBound)
        let end = index(start, offsetBy: range.upperBound - range.lowerBound)
        let rangeLast: Range<Index> = start ..< end
        return String(self[rangeLast])
    }

    func isChar() -> Bool {
        return regexControlString(pattern: "[a-zA-Z]")
    }

    func isNumber() -> Bool {
        return regexControlString(pattern: "^[0-9]*$")
    }

    func regexControlString(pattern: String) -> Bool {
        do {
            let regex = try NSRegularExpression(pattern: pattern, options: [])
            let numberOfMatches = regex.numberOfMatches(
                in: self,
                options: [],
                range: NSRange(location: 0, length: count)
            )
            return numberOfMatches == count
        } catch {
            return false
        }
    }
}

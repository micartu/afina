//
//  String+Regex.swift
//
//
//  Created by Alexey Vorobyov on 16.12.2022.
//

import Foundation

public extension String {
    func matches(forRegex regex: String) -> [String] {
        do {
            let regex = try NSRegularExpression(pattern: regex)
            let results = regex.matches(
                in: self,
                range: NSRange(startIndex..., in: self)
            )
            return results.map {
                String(self[Range($0.range, in: self)!])
            }
        } catch {
            print("invalid regex: \(error.localizedDescription)")
            return []
        }
    }
}

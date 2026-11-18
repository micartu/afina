//
//  String+SplitBalancedswift
//  CommonFun
//
//  Created by Alexey Vorobyov on 17.02.2026.
//

public extension String {
    func splitBalanced(lines n: Int = 2) -> [String] {
        guard n > 1, !self.isEmpty else { return [self] }

        let cleanedString = self.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)

        let words = cleanedString.split(separator: " ").map(String.init)
        guard words.count >= n else {
            return [self]
        }

        let totalLength = cleanedString.count
        let targetLengthPerPart = totalLength / n

        var parts: [String] = []
        var currentPartWords: [String] = []
        var currentPartLength = 0

        for word in words {
            let wordLength = word.count

            if !currentPartWords.isEmpty && currentPartLength + 1 + wordLength > targetLengthPerPart && parts.count < n - 1 {
                parts.append(currentPartWords.joined(separator: " "))

                currentPartWords = [word]
                currentPartLength = wordLength
            } else {
                if !currentPartWords.isEmpty {
                    currentPartLength += 1
                }
                currentPartWords.append(word)
                currentPartLength += wordLength
            }
        }

        if !currentPartWords.isEmpty {
            parts.append(currentPartWords.joined(separator: " "))
        }

        while parts.count < n && parts.count < words.count {
            if let lastPart = parts.last, let lastSpaceIndex = lastPart.lastIndex(of: " ") {
                let lastWord = String(lastPart[lastSpaceIndex...].dropFirst())
                parts[parts.count-1] = String(lastPart[..<lastSpaceIndex])
                parts.append(lastWord)
            } else {
                break
            }
        }
        return parts
    }
}

//
//  HtmlToMarkdown.swift
//  https://gitlab.com/mflint/HTML2Markdown
//
//  Created by Matthew Flint on 2021-12-13.
//

import Foundation

// swiftlint:disable all
enum MarkdownGenerator {
    struct Options: OptionSet {
        let rawValue: Int

        /// Output a pretty bullet `•` instead of an asterisk, for unordered lists
        static let unorderedListBullets = Options(rawValue: 1 << 0)
        /// Keep Non-breaking spaces
        static let keepNBSP = Options(rawValue: 1 << 1)
        static let keepSlashN = Options(rawValue: 1 << 2)
    }
}

extension Element {
    struct OutputContext: OptionSet {
        let rawValue: UInt

        static let isSingleChildInRoot = OutputContext(rawValue: 1 << 0)
        static let isFirstChild = OutputContext(rawValue: 1 << 1)
        static let isFinalChild = OutputContext(rawValue: 1 << 2)
        static let isUnorderedList = OutputContext(rawValue: 1 << 3)
        static let isOrderedList = OutputContext(rawValue: 1 << 4)
    }

    func toMarkdown(options: MarkdownGenerator.Options = []) -> String {
        var markdown = toMarkdown(options: options, context: [], childIndex: 0)

        // we only want a maximum of two consecutive newlines
        markdown = replace(regex: "[\n]{3,}", with: "\n\n", in: markdown)

        return markdown
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func toMarkdown(
        options: MarkdownGenerator.Options,
        context: OutputContext,
        childIndex: Int,
        prefixPostfixBlock _: ((String, String) -> Void)? = nil
    ) -> String {
        var result = ""

        switch self {
        case let .root(children):
            let childrenWithContent = children.filter { $0.shouldRender() }

            for (index, child) in childrenWithContent.enumerated() {
                var context: OutputContext = []
                if childrenWithContent.count == 1 {
                    context.insert(.isSingleChildInRoot)
                }
                if index == 0 {
                    context.insert(.isFirstChild)
                }
                if index == childrenWithContent.count - 1 {
                    context.insert(.isFinalChild)
                }
                result += child.toMarkdown(options: options, context: context, childIndex: index)
            }
        case let .element(tag, children):
            switch tag.name.lowercased() {
            case "p":
                if !context.contains(.isSingleChildInRoot) &&
                    !context.contains(.isFirstChild) {
                    result += "\n"
                }

                result += output(children, options: options).trimmingCharacters(in: .whitespacesAndNewlines)

                if !context.contains(.isSingleChildInRoot) &&
                    !context.contains(.isFinalChild) {
                    result += "\n"
                }
            case "br":
                if !context.contains(.isFinalChild) {
                    result += "  \n"
                }
            // TODO: strip whitespace on the next line of text, immediately after this linebreak
            case "em":
                var prefix = ""
                var postfix = ""

                let blockToPass: (String, String) -> Void = {
                    prefix = $0
                    postfix = $1
                }

                let text = output(children, options: options, prefixPostfixBlock: blockToPass)

                // I'd rather use _ here, but cmark-gfm has better behaviour with *
                result += "\(prefix)*" + text + "*\(postfix)"
            case "strong":
                var prefix = ""
                var postfix = ""

                let blockToPass: (String, String) -> Void = {
                    prefix = $0
                    postfix = $1
                }

                let text = output(children, options: options, prefixPostfixBlock: blockToPass)

                result += "\(prefix)**" + text + "**\(postfix)"
            case "a":
                if let destination = tag.attributes["href"] {
                    result += "[\(output(children, options: options))](\(destination))"
                } else {
                    result += output(children, options: options)
                }
            case "ul":
                if !context.contains(.isFirstChild) {
                    result += "\n\n"
                }
                result += output(children, options: options, context: .isUnorderedList)

                if !context.contains(.isFinalChild) {
                    result += "\n\n"
                }
            case "ol":
                if !context.contains(.isFirstChild) {
                    result += "\n\n"
                }
                result += output(children, options: options, context: .isOrderedList)

                if !context.contains(.isFinalChild) {
                    result += "\n\n"
                }
            case "li":
                if context.contains(.isUnorderedList) {
                    let bullet = options.contains(.unorderedListBullets) ? "•" : "*"
                    result += "\(bullet) \(output(children, options: options))"
                }
                if context.contains(.isOrderedList) {
                    result += "\(childIndex + 1). \(output(children, options: options))"
                }
                if !context.contains(.isFinalChild) {
                    result += "\n"
                }
            default:
                result += output(children, options: options)
            }
        case let .text(text):
            // replace all whitespace with a single space, and escape *
            // Notes:
            // the first space here is an ideographic space, U+3000
            // second space is a regular space, U+0020
            var spaceCharacters = "\u{3000}\u{0020}\t\r"
            if !options.contains(.keepNBSP) {
                spaceCharacters += "\u{00A0}"
            }
            if !options.contains(.keepSlashN) {
                spaceCharacters += "\n"
            }

            let text = replace(regex: "[\(spaceCharacters)]{1,}", with: " ", in: text)

            if !text.isEmpty {
                result += text
                    .replacingOccurrences(of: "*", with: "\\*")
            }
        }

        return result
    }

    private func replace(regex pattern: String, with replacement: String, in string: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return string
        }

        let range = NSRange(location: 0, length: string.utf16.count)

        return regex.stringByReplacingMatches(in: string, options: [], range: range, withTemplate: replacement)
    }

    private func output(
        _ children: [Element],
        options: MarkdownGenerator.Options,
        context: OutputContext = [],
        prefixPostfixBlock: ((String, String) -> Void)? = nil
    ) -> String {
        var result = ""
        let childrenWithContent = children.filter { $0.shouldRender() }

        for (index, child) in childrenWithContent.enumerated() {
            var context = context
            if index == 0 {
                context.insert(.isFirstChild)
            }
            if index == childrenWithContent.count - 1 {
                context.insert(.isFinalChild)
            }
            result += child.toMarkdown(options: options, context: context, childIndex: index, prefixPostfixBlock: prefixPostfixBlock)
        }

        if let prefixPostfixBlock = prefixPostfixBlock {
            if result.hasPrefix(" ") && result.hasSuffix(" ") {
                prefixPostfixBlock(" ", " ")
                result = result.trimmingCharacters(in: .whitespaces)
            } else if result.hasPrefix(" ") {
                prefixPostfixBlock(" ", "")
                result = result.trimmingCharacters(in: .whitespaces)
            } else if result.hasSuffix(" ") {
                prefixPostfixBlock("", " ")
                result = result.trimmingCharacters(in: .whitespaces)
            }
        }
        return result
    }

    private func shouldRender() -> Bool {
        switch self {
        case .root, .text:
            return !isEmpty()
        case let .element(tag, _):
            return tag.name.lowercased() == "br" || !isEmpty()
        }
    }
}

struct HtmlTag {
    let name: String
    let attributes: [String: String]
}

enum Element {
    case root(children: [Element])
    case element(tag: HtmlTag, children: [Element])
    case text(text: String)

    func isEmpty() -> Bool {
        var result: Bool

        switch self {
        case let .root(children):
            result = isEmpty(children)
        case let .element(_, children):
            result = isEmpty(children)
        case let .text(text):
            result = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        return result
    }

    private func isEmpty(_ children: [Element]) -> Bool {
        return children.reduce(into: true) { isEmpty, child in
            isEmpty = isEmpty && child.isEmpty()
        }
    }
}

protocol Content {
    func accept(_ tokenType: TokenType) throws -> Bool
}

final class HTMLText: Content {
    private(set) var text: String = ""

    func accept(_ tokenType: TokenType) throws -> Bool {
        switch tokenType {
        case .closingTagStart,
             .openingTagStart:
            return false
        case let .tagEnd(text),
             let .autoClosingTagEnd(text),
             let .equalsSign(text),
             let .quote(text),
             let .whitespace(text),
             let .text(text):
            self.text += text
            return true
        case .endOfFile:
            return true
        }
    }
}

final class HTMLElement: Content {
    enum Error: Swift.Error {
        case unexpected(tokenType: TokenType)
        case mismatchedOpeningClosingTags(openingTagName: String, closingTagName: String)
    }

    enum ElementContent {
        private static let noContentTags = ["br"]

        // this is a root element - it has no tag, but can have children
        case root(children: [Content])

        // received < waiting for a tag name
        case opening
        // received < and the tag name
        case openingWithName(tagName: String, attributes: [String: String])
        // received <, the tag name and a space... so perhaps an attribute name is coming
        case openingWithNameAndMaybeAttribute(tagName: String, attributes: [String: String])
        // recieved <TAGNAME_ATTRIBUTENAME
        case openingWithNameAttributeName(tagName: String, attributes: [String: String], attributeName: String)
        // received <TAGNAME_ATTRIBUTENAME=
        case openingWithNameAttributeNameEquals(tagName: String, attributes: [String: String], attributeName: String)
        // received <TAGNAME_ATTRIBUTENAME='
        case openingWithNameAttributeNameEqualsQuote(
            tagName: String,
            attributes: [String: String],
            attributeName: String,
            attributeValue: String,
            quote: TokenType
        )

        case opened(tagName: String, attributes: [String: String], children: [Content])

        case closing(
            tagName: String,
            attributes: [String: String],
            children: [Content]
        )
        case closingWithName(
            openingTagName: String,
            closingTagName: String,
            attributes: [String: String],
            children: [Content]
        )
        case closed(tagName: String, attributes: [String: String], children: [Content])

        func accept(_ tokenType: TokenType) throws -> Self? {
            switch (self, tokenType) {
            case let (.root(children), .openingTagStart):
                // offer to children first
                if try offerToLatestChild(children: children, tokenType: tokenType) {
                    return self
                }
                // children aren't interested, so make a new child element
                let newChildren = try makeNewElementChild(children: children, tokenType: tokenType)
                return .root(children: newChildren)
            case let (.root(children), .endOfFile):
                // offer to children first
                if try offerToLatestChild(children: children, tokenType: tokenType) {
                    return self
                }
                // children aren't interested, so parsing is finished
                return self
            case let (.root(children), _):
                // offer to children first
                if try offerToLatestChild(children: children, tokenType: tokenType) {
                    return self
                }
                // children aren't interested, so make a new text child, and treat this
                // token as if it were text
                let newChildren = try makeNewTextChild(children: children, tokenType: tokenType)
                return .root(children: newChildren)
            case (.opening, .openingTagStart),
                 (.opening, .closingTagStart),
                 (.opening, .tagEnd),
                 (.opening, .autoClosingTagEnd),
                 (.opening, .equalsSign),
                 (.opening, .quote),
                 (.opening, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case (.opening, .whitespace):
                // ignore whitespace
                return self
            case let (.opening, .text(text)):
                // this is the opening tag name
                return .openingWithName(tagName: text, attributes: [:])
            case (.openingWithName, .openingTagStart),
                 (.openingWithName, .closingTagStart),
                 (.openingWithName, .equalsSign),
                 (.openingWithName, .quote),
                 (.openingWithName, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.openingWithName(tagName, attributes), .tagEnd):
                // the end of the opening tag
                if Self.noContentTags.contains(tagName) {
                    return .closed(tagName: tagName, attributes: attributes, children: [])
                }
                return .opened(tagName: tagName, attributes: attributes, children: [])
            case let (.openingWithName(tagName, attributes), .autoClosingTagEnd):
                // the end of the element
                return .closed(tagName: tagName, attributes: attributes, children: [])
            case let (.openingWithName(tagName, attributes), .whitespace):
                // we have a name and now a space... so perhaps there's an attribute coming next?
                return .openingWithNameAndMaybeAttribute(tagName: tagName, attributes: attributes)
            case let (.openingWithName(tagName, attributes), .text(text)):
                // adding more to the tag name
                return .openingWithName(tagName: tagName + text, attributes: attributes)
            case (.openingWithNameAndMaybeAttribute, .openingTagStart),
                 (.openingWithNameAndMaybeAttribute, .closingTagStart),
                 (.openingWithNameAndMaybeAttribute, .equalsSign),
                 (.openingWithNameAndMaybeAttribute, .quote),
                 (.openingWithNameAndMaybeAttribute, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.openingWithNameAndMaybeAttribute(tagName, attributes), .tagEnd):
                // the end of the opening tag
                if Self.noContentTags.contains(tagName) {
                    return .closed(tagName: tagName, attributes: attributes, children: [])
                }
                return .opened(tagName: tagName, attributes: attributes, children: [])
            case let (.openingWithNameAndMaybeAttribute(tagName, attributes), .autoClosingTagEnd):
                return .closed(tagName: tagName, attributes: attributes, children: [])
            case (.openingWithNameAndMaybeAttribute, .whitespace):
                return self
            case let (.openingWithNameAndMaybeAttribute(tagName, attributes), .text(text)):
                return .openingWithNameAttributeName(tagName: tagName, attributes: attributes, attributeName: text)
            case (.openingWithNameAttributeName, .openingTagStart),
                 (.openingWithNameAttributeName, .closingTagStart),
                 (.openingWithNameAttributeName, .tagEnd),
                 (.openingWithNameAttributeName, .autoClosingTagEnd),
                 (.openingWithNameAttributeName, .quote),
                 (.openingWithNameAttributeName, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.openingWithNameAttributeName(tagName, attributes, attributeName), .equalsSign):
                return .openingWithNameAttributeNameEquals(tagName: tagName, attributes: attributes, attributeName: attributeName)
            case (.openingWithNameAttributeName, .whitespace):
                return self
            case let (.openingWithNameAttributeName(tagName, attributes, attributeName), .text(text)):
                return .openingWithNameAttributeName(tagName: tagName, attributes: attributes, attributeName: attributeName + text)
            // openingWithNameAttributeNameEquals: expecting a quote to start the attribute value; ignores whitespace
            case (.openingWithNameAttributeNameEquals, .openingTagStart),
                 (.openingWithNameAttributeNameEquals, .closingTagStart),
                 (.openingWithNameAttributeNameEquals, .tagEnd),
                 (.openingWithNameAttributeNameEquals, .autoClosingTagEnd),
                 (.openingWithNameAttributeNameEquals, .equalsSign),
                 (.openingWithNameAttributeNameEquals, .text),
                 (.openingWithNameAttributeNameEquals, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.openingWithNameAttributeNameEquals(tagName, attributes, attributeName), .quote):
                return .openingWithNameAttributeNameEqualsQuote(tagName: tagName, attributes: attributes, attributeName: attributeName, attributeValue: "", quote: tokenType)
            case (.openingWithNameAttributeNameEquals, .whitespace):
                return self
            // openingWithNameAttributeNameEqualsQuote: expecting the attribute value or a closing quote
            case (.openingWithNameAttributeNameEqualsQuote, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .openingTagStart(text)),
                 let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .closingTagStart(text)),
                 let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .tagEnd(text)),
                 let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .autoClosingTagEnd(text)),
                 let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .equalsSign(text)),
                 let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .whitespace(text)),
                 let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .text(text)):
                return .openingWithNameAttributeNameEqualsQuote(tagName: tagName, attributes: attributes, attributeName: attributeName, attributeValue: attributeValue + text, quote: quote)
            case let (.openingWithNameAttributeNameEqualsQuote(tagName, attributes, attributeName, attributeValue, quote), .quote(text)):
                if quote == tokenType {
                    // this quote token matches the quote that opened the attribute value - so this is the end of the value
                    var attributes = attributes
                    attributes[attributeName] = attributeValue
                    return .openingWithName(tagName: tagName, attributes: attributes)
                }
                // this quote doesn't match the quote that opened the attribute value - so treat it as text
                return .openingWithNameAttributeNameEqualsQuote(tagName: tagName, attributes: attributes, attributeName: attributeName, attributeValue: attributeValue + text, quote: quote)
            case (.opened, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.opened(tagName, attributes, children), .openingTagStart):
                // offer to children first
                if try offerToLatestChild(children: children, tokenType: tokenType) {
                    return self
                }
                // children aren't interested, so make a new child element
                let newChildren = try makeNewElementChild(children: children, tokenType: tokenType)
                return .opened(tagName: tagName, attributes: attributes, children: newChildren)
            case let (.opened(tagName, attributes, children), .closingTagStart):
                // offer to children first
                if try offerToLatestChild(children: children, tokenType: tokenType) {
                    return self
                }
                // children aren't interested, start closing our element
                return .closing(tagName: tagName, attributes: attributes, children: children)
            case let (.opened(tagName, attributes, children), _):
                // offer to children first
                if try offerToLatestChild(children: children, tokenType: tokenType) {
                    return self
                }
                // children aren't interested, so make a new text child, and treat this
                // token as if it were text
                let newChildren = try makeNewTextChild(children: children, tokenType: tokenType)
                return .opened(tagName: tagName, attributes: attributes, children: newChildren)
            case (.closing, .openingTagStart),
                 (.closing, .closingTagStart),
                 (.closing, .tagEnd),
                 (.closing, .autoClosingTagEnd),
                 (.closing, .equalsSign),
                 (.closing, .quote),
                 (.closing, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case (.closing, .whitespace):
                // chomp the whitespace
                return self
            case let (.closing(tagName, attributes, children), .text(text)):
                // this is the start of the closing tag name
                return .closingWithName(openingTagName: tagName, closingTagName: text, attributes: attributes, children: children)
            case (.closingWithName, .openingTagStart),
                 (.closingWithName, .closingTagStart),
                 (.closingWithName, .autoClosingTagEnd),
                 (.closingWithName, .equalsSign),
                 (.closingWithName, .quote),
                 (.closingWithName, .endOfFile):
                throw Error.unexpected(tokenType: tokenType)
            case let (.closingWithName(openingTagName, closingTagName, attributes, children), .tagEnd):
                guard openingTagName.lowercased() == closingTagName.lowercased() else {
                    throw Error.mismatchedOpeningClosingTags(openingTagName: openingTagName, closingTagName: closingTagName)
                }
                return .closed(tagName: openingTagName, attributes: attributes, children: children)
            case (.closingWithName, .whitespace):
                // chomp the whitespace
                return self
            case let (.closingWithName(openingTagName, closingTagName, attributes, children), .text(text)):
                // this is the more of the closing tag name
                return .closingWithName(openingTagName: openingTagName, closingTagName: closingTagName + text, attributes: attributes, children: children)
            case (.closed, .endOfFile):
                return self
            case (.closed, _):
                // we are closed, so can't accept any new tokens
                return nil
            }
        }

        private func offerToLatestChild(children: [Content], tokenType: TokenType) throws -> Bool {
            if let lastChild = children.last,
               try lastChild.accept(tokenType) {
                return true
            }

            return false
        }

        private func makeNewElementChild(children: [Content], tokenType: TokenType) throws -> [Content] {
            var children = children
            let newChild = try HTMLElement(openingTagStart: tokenType)
            children.append(newChild)
            return children
        }

        private func makeNewTextChild(children: [Content], tokenType: TokenType) throws -> [Content] {
            var children = children
            let newChild = HTMLText()
            _ = try newChild.accept(tokenType)
            children.append(newChild)
            return children
        }
    }

    var content: ElementContent

    init() {
        content = .root(children: [])
    }

    private init(openingTagStart: TokenType) throws {
        switch openingTagStart {
        case .openingTagStart:
            content = .opening
        case .closingTagStart,
             .tagEnd,
             .autoClosingTagEnd,
             .equalsSign,
             .quote,
             .whitespace,
             .text,
             .endOfFile:
            throw Error.unexpected(tokenType: openingTagStart)
        }
        content = .opening
    }

    func accept(_ tokenType: TokenType) throws -> Bool {
        if let newContent = try content.accept(tokenType) {
            content = newContent
            return true
        }

        return false
    }
}

struct HTMLParser {
    func parse(html: String) throws -> Element {
        let tokens = try Tokenizer().tokenize(html: html)
        return try HTMLParser().parse(tokens: tokens)
    }

    func parse(tokens: [TokenType]) throws -> Element {
        let root = HTMLElement()

        for token in tokens {
            if try root.accept(token) == false {
                // TODO: throw error if a token can't be handed by anything?
                preconditionFailure()
            }
        }

        return root.result()
    }
}

extension Content {
    func result() -> Element {
        if let text = self as? HTMLText {
            return .text(text: text.text)
        }

        if let element = self as? HTMLElement {
            switch element.content {
            case let .root(children):
                let elements = children.map { $0.result() }
                return .root(children: elements)
            case let .closed(tagName, attributes, children):
                let elements = children.map { $0.result() }
                let tag = HtmlTag(name: tagName, attributes: attributes)
                return .element(tag: tag, children: elements)
            default:
                fatalError()
            }
        }

        fatalError()
    }
}

enum TokenType: Equatable {
    case openingTagStart(String)
    case closingTagStart(String)
    case tagEnd(String)
    case autoClosingTagEnd(String)
    case equalsSign(String)
    case quote(String)
    case whitespace(String)
    case text(String)
    case endOfFile
}

private protocol Token: AnyObject {
    init()
    func accept(scanner: Scanner) -> TokenType?
}

private class TagStartToken: Token {
    required init() {}

    func accept(scanner: Scanner) -> TokenType? {
        var scanned = ""

        if let openingBracket = scanner.scanString("<") {
            scanned += openingBracket
            let fallbackIndex = scanner.currentIndex

            // we have "<", but is there more? Start by chomping any whitespace
            if let whitespace = scanner.scanCharacters(from: .whitespacesAndNewlines) {
                scanned += whitespace
            }

            if let slash = scanner.scanString("/") {
                // there's a slash!
                scanned += slash
                return .closingTagStart(scanned)
            }

            // there's no slash, so rewind back to the fallback index
            // and just return "<"
            scanner.currentIndex = fallbackIndex
            return .openingTagStart("<")
        }

        return nil
    }
}

private class TagEndToken: Token {
    required init() {}

    func accept(scanner: Scanner) -> TokenType? {
        if let closingBracket = scanner.scanString(">") {
            return .tagEnd(closingBracket)
        }
        return nil
    }
}

private class AutoclosingTagEndToken: Token {
    required init() {}

    func accept(scanner: Scanner) -> TokenType? {
        let fallbackIndex = scanner.currentIndex
        var scanned = ""

        if let slash = scanner.scanString("/") {
            scanned += slash

            // chomp any whitespace
            if let whitespace = scanner.scanCharacters(from: .whitespacesAndNewlines) {
                scanned += whitespace
            }

            if let closingBracket = scanner.scanString(">") {
                // there's a ">"
                scanned += closingBracket
                return .autoClosingTagEnd(scanned)
            }

            // there's no ">", so rewind back to the fallback index
            // and return nothing
            scanner.currentIndex = fallbackIndex
            return nil
        }

        return nil
    }
}

private class EqualSignToken: Token {
    required init() {}

    func accept(scanner: Scanner) -> TokenType? {
        if let equals = scanner.scanString("=") {
            return .equalsSign(equals)
        }
        return nil
    }
}

private class QuoteToken: Token {
    required init() {}

    func accept(scanner: Scanner) -> TokenType? {
        if let quote = scanner.scanString("'") ??
            scanner.scanString("\"") {
            return .quote(quote)
        }
        return nil
    }
}

private class WhitespaceToken: Token {
    required init() {}

    private static let characterSet = CharacterSet.whitespacesAndNewlines

    func accept(scanner: Scanner) -> TokenType? {
        if let whitespace = scanner.scanCharacters(from: Self.characterSet) {
            return .whitespace(whitespace)
        }
        return nil
    }
}

private extension CharacterSet {
    func containsUnicodeScalars(of character: Character) -> Bool {
        return character.unicodeScalars.allSatisfy(contains(_:))
    }
}

private class TextToken: Token {
    private static let delimiters = CharacterSet(charactersIn: "<>/='\"").union(.whitespacesAndNewlines)
    private static let allowedFirstCharacter = CharacterSet(charactersIn: "<>'=\"").union(.whitespacesAndNewlines).inverted

    required init() {}

    func accept(scanner: Scanner) -> TokenType? {
        let fallbackIndex = scanner.currentIndex
        if let firstCharacter = scanner.scanCharacter(),
           Self.allowedFirstCharacter.containsUnicodeScalars(of: firstCharacter) {
            var scanned = String(firstCharacter)

            if let more = scanner.scanUpToCharacters(from: Self.delimiters) {
                scanned += more
            }

            return .text(scanned.stringByDecodingHTMLEntities)
        }

        // failed - so rewind
        scanner.currentIndex = fallbackIndex
        return nil
    }
}

struct Tokenizer {
    private static let tokens: [Token] = [
        TagStartToken(),
        TagEndToken(),
        AutoclosingTagEndToken(),
        EqualSignToken(),
        QuoteToken(),
        WhitespaceToken(),
        TextToken()
    ]

    enum Error: Swift.Error {
        case unclaimed(String)
    }

    func tokenize(html: String) throws -> [TokenType] {
        var result = [TokenType]()

        let scanner = Scanner(string: html)
        scanner.charactersToBeSkipped = nil

        while !scanner.isAtEnd {
            var claimed = false

            for token in Self.tokens {
                if let token = token.accept(scanner: scanner) {
                    result.append(token)
                    claimed = true
                    break
                }
            }

            guard claimed else {
                let remaining = html[scanner.currentIndex...]
                throw Error.unclaimed(String(remaining))
            }
        }

        result.append(.endOfFile)

        return result
    }
}

// swiftlint:enable all

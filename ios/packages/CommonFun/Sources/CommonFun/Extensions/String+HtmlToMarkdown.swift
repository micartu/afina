//
//  String+HtmlToMarkdown.swift
//
//
//  Created by Alexey Vorobyov on 19.12.2023.
//

import Foundation

public extension String {
    var htmlToMarkdown: String? {
        guard let dom = try? HTMLParser().parse(html: self) else { return nil }
        let result = dom.toMarkdown(options: [.unorderedListBullets, .keepNBSP, .keepSlashN])
        return result
    }
}

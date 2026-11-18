//
//  CoverPath.swift
//  Afina
//

import Foundation

struct CoverPath: Identifiable {
    var id: String { cover?.id ?? UUID().uuidString }
    var cover: CoverContainer?

    mutating func setCover<T>(_ cover: T, onDismiss: (() -> Void)? = nil) where T: Codable & Identifiable & Hashable {
        self.cover = CoverContainer(cover, onDismiss: onDismiss)
    }
}

//
//  SheetContainer.swift
//  Afina
//

import Foundation

struct SheetContainer: Identifiable {
    let id: String
    let sheet: Any
    let onDismiss: (() -> Void)?

    init<T>(_ sheet: T, onDismiss: (() -> Void)? = nil) where T: Codable & Identifiable & Hashable {
        self.id = String(describing: T.self)
        self.sheet = sheet
        self.onDismiss = onDismiss
    }
}

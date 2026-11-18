//
//  AlertButton.swift
//  Afina
//

import SwiftUI

struct AlertButton: Identifiable {
    let id = UUID()
    let title: String
    let role: ButtonRole?
    let action: () -> Void

    static func actionButton(title: String, action: @escaping () -> Void = {}) -> AlertButton {
        AlertButton(title: title, role: nil, action: action)
    }

    static func cancelButton(title: String, action: @escaping () -> Void = {}) -> AlertButton {
        AlertButton(title: title, role: .cancel, action: action)
    }

    static func destructiveButton(title: String, action: @escaping () -> Void = {}) -> AlertButton {
        AlertButton(title: title, role: .destructive, action: action)
    }
}

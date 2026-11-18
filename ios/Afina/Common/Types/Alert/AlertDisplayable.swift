//
//  AlertDisplayable.swift
//  Afina
//

import Foundation

protocol AlertDisplayable {
    var title: String { get }
    var message: String? { get }
    var buttons: [AlertButton] { get }
}

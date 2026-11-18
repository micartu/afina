//
//  AlertPath.swift
//  Afina
//

import Foundation

struct AlertPath {
    var alert: AlertDisplayable?

    mutating func setAlert<T>(_ alert: T) where T: AlertDisplayable {
        self.alert = alert
    }
}

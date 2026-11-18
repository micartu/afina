//
//  CoverFactoryKey.swift
//  Afina
//

import SwiftUI

struct CoverFactoryKey: PreferenceKey {
    static var defaultValue: [String: NavigationViewFactory] = [:]

    static func reduce(
        value: inout [String: NavigationViewFactory],
        nextValue: () -> [String: NavigationViewFactory]
    ) {
        value.merge(nextValue()) { $1 }
    }
}

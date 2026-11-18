//
//  View+Alert.swift
//  Afina
//

import SwiftUI

extension View {
    func alert(for alertPath: Binding<AlertPath>) -> some View {
        modifier(AlertModifier(alertPath: alertPath))
    }

    func sheet(for sheetPath: Binding<SheetPath>) -> some View {
        modifier(SheetModifier(sheetPath: sheetPath))
    }

    func cover(for data: Binding<CoverPath>) -> some View {
        modifier(CoverModifier(data: data))
    }
}

extension View {
    func sheetDestination<D, C>(for data: D.Type, @ViewBuilder sheet: @escaping (D) -> C) -> some View
        where D: Identifiable & Hashable, C: View {
        preference(key: SheetFactoryKey.self, value: [String(describing: data): NavigationViewFactory(data, sheet)])
    }

    func coverDestination<D, C>(for data: D.Type, @ViewBuilder cover: @escaping (D) -> C) -> some View
        where D: Identifiable & Hashable, C: View {
        preference(key: CoverFactoryKey.self, value: [String(describing: data): NavigationViewFactory(data, cover)])
    }
}

//
//  SheetModifier.swift
//  Afina
//

import SwiftUI

struct SheetModifier: ViewModifier {
    @Binding var sheetPath: SheetPath

    init(sheetPath: Binding<SheetPath>) {
        _sheetPath = sheetPath
    }

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(SheetFactoryKey.self) { factories in
                self.factories = factories
            }
            .sheet(
                isPresented: Binding(
                    get: { sheetPath.sheet != nil },
                    set: { if !$0 { close() } }
                ),
                onDismiss: {
                    sheetPath.sheet?.onDismiss?()
                },
                content: {
                    if let sheet = sheetPath.sheet,
                       let factory = factories[sheet.id] {
                        factory.factory(sheet.sheet)
                    } else {
                        EmptyView()
                    }
                }
            )
    }

    @State private var factories: [String: NavigationViewFactory] = [:]

    private func close() {
        sheetPath.sheet = nil
    }
}

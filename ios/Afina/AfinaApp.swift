//
//  AfinaApp.swift
//  Afina
//
//  Created by Michael Artuerhof on 29.10.2026.
//

import SwiftUI

@main
struct AfinaApp: App {
#if os(iOS) || os(xrOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
#else
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
#endif

    @StateObject private var appCoordinator: AppCoordinator

    init() {
        // the container cannot be built before its factories are registered
        DependencyInjection.boot()
        _appCoordinator = StateObject(wrappedValue: AppCoordinator())
    }

    var body: some Scene {
        WindowGroup {
            appCoordinator.rootView
                // the pick from the Statistics tab, applied to every string literal
                .environment(\.locale, appCoordinator.interfaceLocale)
        }
    }
}

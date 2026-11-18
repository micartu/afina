//
//  DependencyInjection.swift
//  Afina
//

import Foundation

/// Needle's generated factories have to be registered before the first
/// `AppComponent` is constructed. The moment differs per platform: on iOS the
/// delegate runs `willFinishLaunching` before the SwiftUI scene is built, while on
/// macOS the delegate is created early but `applicationDidFinishLaunching` is too
/// late -- `App.body` is already evaluated by then.
///
/// Booting explicitly, and only once, lets the app start the container from
/// whichever hook runs first.
enum DependencyInjection {
    private static let lock = NSLock()
    private static var isBooted = false

    /// Registers the generated provider factories. Calling it again is a no-op.
    static func boot() {
        lock.lock()
        defer { lock.unlock() }
        guard !isBooted else { return }
        isBooted = true
        registerProviderFactories()
    }
}

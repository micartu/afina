//
//  Module+Finance.swift
//  Caching
//
//  Finance domain helpers on top of the generic StorageKit based module.
//

import CoreData
import Foundation

public extension Module {
    /// Location of the sqlite file used by the app.
    /// The database lives in Application Support so it is not exposed to Files.app.
    static var defaultStoreURL: URL {
        let fm = FileManager.default
        let base = (try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("Afina", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("CachingModel.sqlite")
    }

    /// Creates the on-disk finance storage in an app-friendly location.
    /// When the existing file cannot be opened (for example after a model change
    /// without a migration) it is recreated instead of crashing the app.
    static func initializeFinance(url: URL = defaultStoreURL) -> Storage {
        StorageKit.addStorage(
            type: .coreDataAtURL(
                dataModelName: model,
                bundle: Bundle.module,
                url: url
            )
        )
    }
}

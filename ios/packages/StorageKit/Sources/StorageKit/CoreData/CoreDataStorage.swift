//
//  CoreDataStorage.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

struct CoreDataConfiguration {
    var storeType = CoreDataStorage.StoreType.sql
    var dataModelName = "StorageKit"
    var bundle = Bundle.main
    /// explicit location of the sqlite file; when nil the Documents directory is used
    var storeURL: URL?
    var removeDBIfCannotInit = false
    var managedObjectModelType: ManagedObjectModelType.Type = NSManagedObjectModel.self
    var persistentStoreCoordinatorType: PersistentStoreCoordinatorType.Type = PersistentStoreCoordinator.self
    var managedObjectContext: ManagedObjectContextType.Type = NSManagedObjectContext.self
}

final class CoreDataStorage {
    enum StoreType {
        case sql
        case memory

        var rawValue: String {
            switch self {
            case .sql:
                return NSSQLiteStoreType
            case .memory:
                return NSInMemoryStoreType
            }
        }
    }

    var mainContext: StorageContext? {
        return mainManagedObjectContext
    }

    private let lock = NSRecursiveLock()

    private(set) var mainManagedObjectContext: ManagedObjectContextType
    private(set) var backgroundNotSyncedObjContext: ManagedObjectContextType?
    private(set) var backgroundSyncedObjContext: ManagedObjectContextType?
    private let backgroundTaskQueue = DispatchQueue(label: "com.StorageKit.coreDataStorage")
    private let configuration: CoreDataConfiguration
    private let coreDataObserver: CoreDataObserver

    init(configuration: CoreDataConfiguration = CoreDataConfiguration()) {
        self.configuration = configuration

        let managedObjectModel = CoreDataStorage.makeManagedObjectModel(for: configuration)
        let persistentStoreCoordinator = CoreDataStorage.makePersistentStoreCoordinator(
            managedObjectModel: managedObjectModel,
            configuration: configuration
        )
        mainManagedObjectContext = configuration.managedObjectContext.init(
            concurrencyType: .mainQueueConcurrencyType
        )
        mainManagedObjectContext.persistentStoreCoordinatorType = persistentStoreCoordinator

        coreDataObserver = CoreDataObserver()
        coreDataObserver.delegate = self
    }

    private static func makeManagedObjectModel(for configuration: CoreDataConfiguration) -> ManagedObjectModelType {
        guard let modelURL = configuration.bundle.url(
            forResource: configuration.dataModelName,
            withExtension: "momd"
        ) else {
            fatalError("Error loading model from bundle")
        }
        guard let managedObjectModel = configuration.managedObjectModelType.init(
            contentsOf: modelURL
        ) else {
            fatalError("Error initializing mom from: \(modelURL)")
        }
        return managedObjectModel
    }

    private static func removeDB(url: URL) -> Bool {
        var removeError: NSError?
        let deleteSuccess: Bool
        do {
            let path = url.path
            let walUrl = URL(fileURLWithPath: path + "-wal")
            let shmUrl = URL(fileURLWithPath: path + "-shm")

            try FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: walUrl)
            try? FileManager.default.removeItem(at: shmUrl)

            deleteSuccess = true
        } catch let error as NSError {
            removeError = error
            deleteSuccess = false
        }

        if deleteSuccess {
            print(">>> db: '\(url.absoluteString)' successfully deleted, create and initialize a new one...")
        } else {
            print(">>> An error has occured while deleting '\(url.absoluteString)'")
            print(">>> Error description: \(removeError.debugDescription)")
        }
        return deleteSuccess
    }

    /// Options used to open an on-disk store. They enable automatic lightweight
    /// migration so that a store created by an older model version is migrated
    /// in place instead of failing to open (which used to crash the app at launch).
    private static let persistentStoreOptions: [AnyHashable: Any] = [
        NSMigratePersistentStoresAutomaticallyOption: true,
        NSInferMappingModelAutomaticallyOption: true
    ]

    private static func makePersistentStoreCoordinator(
        managedObjectModel: ManagedObjectModelType,
        configuration: CoreDataConfiguration
    ) -> PersistentStoreCoordinatorType {
        let persistentStoreCoordinator = configuration.persistentStoreCoordinatorType.init(
            managedObjectModel: managedObjectModel
        )
        let storeURL = self.storeURL(configuration: configuration)
        do {
            try persistentStoreCoordinator.addPersistentStore(
                ofType: configuration.storeType.rawValue,
                configurationName: nil,
                at: storeURL,
                options: persistentStoreOptions
            )
        } catch {
            // try to remove current db and start again:
            if configuration.removeDBIfCannotInit {
                var cfg = configuration
                cfg.removeDBIfCannotInit = false
                // A store created by an incompatible model cannot be opened by any
                // migration, so drop it and create a new one.
                if removeDB(url: storeURL) {
                    return makePersistentStoreCoordinator(
                        managedObjectModel: managedObjectModel,
                        configuration: cfg
                    )
                }
                print(">>> couldn't remove store '\\(storeURL.absoluteString)' after open error: \\(error)")
                addInMemoryStoreAsFallback(to: persistentStoreCoordinator)
            } else {
                print(">>> couldn't add persistent store '\(storeURL.absoluteString)': \(error)")
                print(">>> falling back to an in-memory store, the app continues without on-disk storage")
                addInMemoryStoreAsFallback(to: persistentStoreCoordinator)
            }
        }
        return persistentStoreCoordinator
    }

    /// Last resort used when an on-disk store can't be opened even after the
    /// delete-and-retry: run on an in-memory store so the app stays usable
    /// instead of crashing at launch. Data won't survive a restart, but the
    /// app will keep working.
    private static func addInMemoryStoreAsFallback(to persistentStoreCoordinator: PersistentStoreCoordinatorType) {
        do {
            try persistentStoreCoordinator.addPersistentStore(
                ofType: NSInMemoryStoreType,
                configurationName: nil,
                at: nil,
                options: nil
            )
        } catch {
            fatalError("Error creating in-memory store: \(error)")
        }
    }

    private static func storeURL(configuration: CoreDataConfiguration) -> URL {
        if let url = configuration.storeURL {
            return url
        }
        let urls = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        let docURL = urls[urls.endIndex - 1]
        return docURL.appendingPathComponent("\(configuration.dataModelName).sqlite")
    }
}

// MARK: - StorageType

extension CoreDataStorage: Storage {
    private func makeSepPrivateContext(syncWithMainContext: Bool) -> ManagedObjectContextType {
        let managedObjectContextType = configuration.managedObjectContext
        let moc = managedObjectContextType.init(
            concurrencyType: .privateQueueConcurrencyType
        )
        moc.contextParent = mainManagedObjectContext
        (moc as? NSManagedObjectContext)?.automaticallyMergesChangesFromParent = syncWithMainContext
        return moc
    }

    private func makePrivateContext(syncWithMainContext: Bool) -> ManagedObjectContextType {
        lock.lock(); defer { lock.unlock() }
        if syncWithMainContext {
            if let back = backgroundSyncedObjContext {
                return back
            }
        } else {
            if let back = backgroundNotSyncedObjContext {
                return back
            }
        }
        let moc = makeSepPrivateContext(syncWithMainContext: syncWithMainContext)
        if syncWithMainContext {
            backgroundSyncedObjContext = moc
        } else {
            backgroundNotSyncedObjContext = moc
        }
        return moc
    }

    func performBackgroundTask(syncWithMainContext: Bool, taskClosure: @escaping TaskClosure) {
        backgroundTaskQueue.async { [weak self] in
            let context = self?.makePrivateContext(syncWithMainContext: syncWithMainContext)
            context?.perform {
                taskClosure(context)
            }
        }
    }

    func getThreadSafeEntities<T: StorageEntityType>(
        for destinationContext: StorageContext,
        originalContext _: StorageContext,
        originalEntities: [T],
        completion: @escaping ([T]) -> Void
    ) throws {
        guard T.self is NSManagedObject.Type else {
            throw StorageKitErrors.Entity.wrongType
        }

        guard let destinationContext = destinationContext as? NSManagedObjectContext else {
            throw StorageKitErrors.Context.wrongType
        }

        let threadSafeEntities: [T] = originalEntities.lazy
            .compactMap { $0 as? NSManagedObject }
            .compactMap { $0.objectID }
            .compactMap { destinationContext.object(with: $0) }
            .compactMap { $0 as? T }

        completion(threadSafeEntities)
    }
}

// MARK: - CoreDataObserverDelegate

extension CoreDataStorage: CoreDataObserverDelegate {
    func contextDidSave(context: ManagedObjectContextType) {
        if context.contextParent === mainManagedObjectContext {
            // make sure we're on the queue appropriate for the main context's one
            mainManagedObjectContext.perform { [weak self] in
                do {
                    try self?.mainManagedObjectContext.save()
                } catch {
                    print(">> error while saving main context: \(error)")
                }
            }
        }
    }
}

//
//  StorageKit.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//  copied from https://github.com/StorageKit/StorageKit
//  but used Core Data and removed support for Realm db
//

import Foundation

/**
 Main class of the library `StorageKit`. It provides a static method to create a new `Storage` object.
 You don't need an istance of this class since has just a static method.
 This is a `final` class. It means that you cannot override it. You shouldn't need it.
 */
public enum StorageKit {
    /**
         Type of storage supported by StorageKit. You must use this enum to create a new `Storage` object
         with the method `addStorage(type:)`
     */
    public enum StorageType {
        /**
             CoreData storage. It has as associated value the data model name.
             Example:

             ```
             .CoreData("myDataModel")
             ```
         */
        case coreData(dataModelName: String)

        /**
             CoreData storage. It has as associated value the data model name,
             but in another bundle
             Example:

             ```
             .CoreData("myDataModel", bundle: Bundle.main)
             ```
         */
        case coreDataBundled(dataModelName: String, bundle: Bundle)
        /**
             CoreData storage build in memory.
              useful for tests
             Example:

             ```
             .CoreDataInMemory("myDataModel")
             ```
         */
        case coreDataInMemory(dataModelName: String)

        /**
             CoreData storage build in memory. But from another module
              useful for tests
             Example:

             ```
             .coreDataInMemoryBundled("myDataModel", bundle: Bundle.main)
             ```
         */
        case coreDataInMemoryBundled(dataModelName: String, bundle: Bundle)

        /**
             CoreData storage that lives in an explicit file location. It keeps the
             data model in another bundle (useful for SPM packages carrying models)
             and it lets the caller decide where the sqlite file is stored.
             Example:

             ```
             .coreDataAtURL("myDataModel", bundle: Bundle.module, url: url)
             ```
         */
        case coreDataAtURL(dataModelName: String, bundle: Bundle, url: URL)
    }

    /**
         This method is the entry point of `StorageKit`. It allows you to create a new `Storage` object.
         The type of storage to create is specified as parameter of the method.
         Since it's a static method, you don't need an istance of `StorageKit`.

         Example:

         ```
         let storage = StorageKit.addStorage(type: .Realm)
         ```

         - Parameter type: Type of storage to create
         - Returns: `Storage` object
     */
    public static func addStorage(type: StorageKit.StorageType) -> Storage {
        switch type {
        case let .coreData(dataModelName):
            return createCoreDataStorage(for: dataModelName)
        case let .coreDataBundled(dataModelName, bundle):
            return createCoreDataStorage(for: dataModelName, bundle: bundle)
        case let .coreDataInMemory(dataModelName):
            return createCoreDataStorageInMemory(for: dataModelName)
        case let .coreDataInMemoryBundled(dataModelName, bundle):
            return createCoreDataStorageInMemory(
                for: dataModelName,
                bundle: bundle
            )
        case let .coreDataAtURL(dataModelName, bundle, url):
            return createCoreDataStorage(
                for: dataModelName,
                bundle: bundle,
                storeURL: url
            )
        }
    }
}

// MARK: - Storage method factories

private extension StorageKit {
    static func createCoreDataStorage(
        for dataModelName: String,
        bundle: Bundle = Bundle.main,
        storeURL: URL? = nil
    ) -> CoreDataStorage {
        var configuration = CoreDataConfiguration()
        configuration.dataModelName = dataModelName
        configuration.bundle = bundle
        configuration.storeURL = storeURL
        configuration.removeDBIfCannotInit = true
        return CoreDataStorage(configuration: configuration)
    }

    static func createCoreDataStorageInMemory(
        for dataModelName: String,
        bundle: Bundle = Bundle.main
    ) -> CoreDataStorage {
        var configuration = CoreDataConfiguration()
        configuration.storeType = CoreDataStorage.StoreType.memory
        configuration.dataModelName = dataModelName
        configuration.bundle = bundle
        return CoreDataStorage(configuration: configuration)
    }
}

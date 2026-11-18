//
//  PersistentStoreCoordinator.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

final class PersistentStoreCoordinator: NSPersistentStoreCoordinator,
                                        PersistentStoreCoordinatorType,
                                        @unchecked Sendable {
    required init(managedObjectModel model: ManagedObjectModelType) {
        guard let mom = model as? NSManagedObjectModel else {
            fatalError("model is not type NSManagedObjectModel")
        }
        super.init(managedObjectModel: mom)
    }

    @discardableResult
    func addPersistentStore(
        ofType storeType: String,
        configurationName configuration: String?,
        at storeURL: URL?,
        options: [AnyHashable: Any]?
    ) throws -> PersistentStoreType {
        let storeType = try super.addPersistentStore(
            ofType: storeType,
            configurationName: configuration,
            at: storeURL,
            options: options
        )
        return storeType
    }
}

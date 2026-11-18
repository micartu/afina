//
//  PersistentStoreCoordinatorType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

protocol PersistentStoreCoordinatorType: AnyObject {
    init(managedObjectModel model: ManagedObjectModelType)

    @discardableResult
    func addPersistentStore(
        ofType storeType: String,
        configurationName configuration: String?,
        at storeURL: URL?,
        options: [AnyHashable: Any]?
    ) throws -> PersistentStoreType
}

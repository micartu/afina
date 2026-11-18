//
//  NSManagedObjectContext+ManagedObjectContextType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

extension NSManagedObjectContext: ManagedObjectContextType {
    var contextParent: ManagedObjectContextType? {
        get {
            return parent
        }
        set {
            guard let moc = newValue as? NSManagedObjectContext else { return }
            parent = moc
        }
    }

    var persistentStoreCoordinatorType: PersistentStoreCoordinatorType? {
        get {
            return persistentStoreCoordinator as? PersistentStoreCoordinatorType
        }
        set {
            persistentStoreCoordinator = newValue as? NSPersistentStoreCoordinator
        }
    }
}

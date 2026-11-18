//
//  ManagedObjectContextType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

protocol ManagedObjectContextType: StorageContext {
    var persistentStoreCoordinatorType: PersistentStoreCoordinatorType? { get set }
    var contextParent: ManagedObjectContextType? { get set }

    init(concurrencyType: NSManagedObjectContextConcurrencyType)

    func save() throws
    func perform(_ block: @escaping @Sendable () -> Void)
}

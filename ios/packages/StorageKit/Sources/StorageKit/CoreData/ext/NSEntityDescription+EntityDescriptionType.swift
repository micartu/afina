//
//  NSEntityDescription+EntityDescriptionType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

extension NSEntityDescription: EntityDescriptionType {
    static func insertNewObject(
        forEntityName entityName: String,
        into context: StorageWritableContext
    ) -> StorageEntityType {
        guard let moc = context as? NSManagedObjectContext else {
            fatalError("context is not NSManagedObjectContext")
        }
        let entity = insertNewObject(forEntityName: entityName, into: moc)
        return entity
    }
}

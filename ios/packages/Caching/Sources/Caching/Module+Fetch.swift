//
//  Module+Fetch.swift
//
//
//  Created by Michael Artuerhof on 29.09.2022.
//

import CoreData
import Foundation

public extension Module {
}

extension Module {
    static func generalFetchManagerFor<T: NSManagedObject>(
        _ request: NSFetchRequest<T>,
        storage: Storage
    ) -> FetchManagerProtocol {
        if let context = storage.mainContext as? NSManagedObjectContext {
            request.predicate = NSPredicate(value: true)
            request.returnsObjectsAsFaults = false
            request.fetchBatchSize = 20
            let frc = NSFetchedResultsController(
                fetchRequest: request,
                managedObjectContext: context,
                sectionNameKeyPath: nil,
                cacheName: nil
            )
            return FetchManager(fetchedResultsController: frc)
        }
        fatalError("generalFetchManagerFor: no main context?")
    }
}

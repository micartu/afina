//
//  NSManagedObjectContext+StorageContext.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

extension NSManagedObjectContext: StorageIdentifiableContext {}

// MARK: - StorageDeletableContext

extension NSManagedObjectContext: StorageDeletableContext {
    public func delete<T: StorageEntityType>(_ entity: T) throws {
        try delete([entity])
    }

    public func delete<T: StorageEntityType>(_ entities: [T]) throws {
        guard entities is [NSManagedObject] else {
            throw StorageKitErrors.Entity.wrongType
        }

        entities.lazy
            .compactMap { $0 as? NSManagedObject }
            .forEach { delete($0) }

        guard hasChanges else { return }
        try save()
    }

    public func deleteAll<T: StorageEntityType>(_ entityType: T.Type) throws {
        guard entityType is NSManagedObject.Type else {
            throw StorageKitErrors.Entity.wrongType
        }

        let request = NSFetchRequest<NSFetchRequestResult>(entityName: T.name)
        request.includesPropertyValues = false

        guard let result = try? fetch(request), let entries = result as? [NSManagedObject] else { return }
        entries.forEach { delete($0) }

        try save()
    }
}

// MARK: - StorageWritableContext

extension NSManagedObjectContext: StorageWritableContext {
    public func addOrUpdate<T: StorageEntityType>(_ entity: T) throws {
        guard entity is NSManagedObject else {
            throw StorageKitErrors.Entity.wrongType
        }

        try save()
    }

    public func addOrUpdate<T: StorageEntityType>(_ entities: [T]) throws {
        guard entities is [NSManagedObject] else {
            throw StorageKitErrors.Entity.wrongType
        }

        try save()
    }

    public func create<T: StorageEntityType>() throws -> T? {
        guard T.self is NSManagedObject.Type else {
            throw StorageKitErrors.Entity.wrongType
        }

        return NSEntityDescription.insertNewObject(forEntityName: T.name, into: self) as? T
    }
}

// MARK: - StorageUpdatableContext

extension NSManagedObjectContext: StorageUpdatableContext {
    public func update(transform: @escaping () -> Void) throws {
        var capturedError: Error?
        performAndWait {
            transform()
            do {
                try self.save()
            } catch {
                capturedError = error
            }
        }
        if let error = capturedError {
            throw error
        }
    }
}

// MARK: - StorageReadableContext

extension NSManagedObjectContext: StorageReadableContext {
    public func directFetch<T>(
        predicate: NSPredicate?,
        sortDescriptors: [SortDescriptor]?
    ) throws -> [T]? where T: StorageEntityType {
        guard T.self is NSManagedObject.Type else {
            throw StorageKitErrors.Entity.wrongType
        }

        let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: T.name)
        fetchRequest.predicate = predicate

        let sorts = sortDescriptors?.compactMap { NSSortDescriptor(key: $0.key, ascending: $0.ascending) }
        fetchRequest.sortDescriptors = sorts

        return try fetch(fetchRequest).compactMap { $0 as? T }
    }

    public func fetch<T: StorageEntityType>(
        predicate: NSPredicate?,
        sortDescriptors: [SortDescriptor]?,
        completion: @escaping FetchCompletionClosure<T>
    ) throws {
        guard T.self is NSManagedObject.Type else {
            throw StorageKitErrors.Entity.wrongType
        }

        let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: T.name)
        fetchRequest.predicate = predicate
        // Keep the default .managedObjectResultType so the store applies the sort
        // descriptors. NSAsynchronousFetchRequest only guarantees that its result
        // NSManagedObjects stay valid for the duration of its completion block.
        // So here, while we are still inside that block (on the context queue), we
        // snap the object IDs immediately. Later - e.g. after deletes run on the
        // merged contexts, like the crash in NetFun.returnNetAndUpdateCacheWith -
        // the objects may be gone; the previous code dereferenced them via a cast
        // inside the deferred `perform` block, which crashed the app
        // (EXC_BAD_ACCESS in _arrayConditionalCast reading a dangling isa).
        // NSManagedObjectID is immutable and safe; live objects are materialized
        // again on the context's own queue with existingObject(with:), which
        // throws for rows deleted in the meanwhile.

        let sorts = sortDescriptors?.compactMap { NSSortDescriptor(key: $0.key, ascending: $0.ascending) }
        fetchRequest.sortDescriptors = sorts

        let asynchronousFetchRequest = NSAsynchronousFetchRequest(
            fetchRequest: fetchRequest
        ) { [weak self] asynchronousFetchResult in
            // Still inside the async completion: results are guaranteed valid here.
            // Extract only value-type object IDs before the completion block ends.
            let objectIDs: [NSManagedObjectID]
            switch asynchronousFetchResult.finalResult {
            case let objects as [NSManagedObject]:
                objectIDs = objects.compactMap { $0.objectID }
            case let idObjects as [NSManagedObjectID]:
                objectIDs = idObjects
            default:
                objectIDs = []
            }
            self?.perform {
                guard let self else {
                    completion(nil)
                    return
                }
                let mapped: [T] = objectIDs.compactMap {
                    (try? self.existingObject(with: $0)) as? T
                }
                completion(mapped.isEmpty ? nil : mapped)
            }
        }

        do {
            try execute(asynchronousFetchRequest)
        } catch {
            print("NSAsynchronousFetchRequest error: \(error)")
        }
    }

    public func countObjects<T: StorageEntityType>(of type: T.Type, predicate: NSPredicate) throws -> Int {
        guard type is NSManagedObject.Type else {
            throw StorageKitErrors.Entity.wrongType
        }
        let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: type.name)
        fetchRequest.predicate = predicate
        fetchRequest.fetchLimit = 1
        return try count(for: fetchRequest)
    }
}

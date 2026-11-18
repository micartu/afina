//
//  StorageContext+Unavailable.swift
//  Caching
//
//  A context which is used when the storage could not be created.
//  It keeps the repository API total instead of crashing the app.
//

import Foundation

final class UnavailableStorageContext: StorageContext {
    var identifier: String { "unavailable" }

    private enum Failure: Error {
        case noStorage
    }

    func create<T>() throws -> T? where T: StorageEntityType {
        throw Failure.noStorage
    }

    func addOrUpdate<T>(_ entity: T) throws where T: StorageEntityType {
        throw Failure.noStorage
    }

    func addOrUpdate<T>(_ entities: [T]) throws where T: StorageEntityType {
        throw Failure.noStorage
    }

    func fetch<T>(completion: @escaping FetchCompletionClosure<T>) throws where T: StorageEntityType {
        completion(nil)
    }

    func directFetch<T>() throws -> [T]? where T: StorageEntityType {
        nil
    }

    func directFetch<T>(
        predicate: NSPredicate?,
        sortDescriptors: [StorageKitSortDescriptor]?
    ) throws -> [T]? where T: StorageEntityType {
        nil
    }

    func countObjects<T>(of type: T.Type, predicate: NSPredicate) throws -> Int where T: StorageEntityType {
        0
    }

    func fetch<T>(
        predicate: NSPredicate?,
        sortDescriptors: [StorageKitSortDescriptor]?,
        completion: @escaping FetchCompletionClosure<T>
    ) throws where T: StorageEntityType {
        completion(nil)
    }

    func update(transform: @escaping () -> Void) throws {}

    func delete<T>(_ entity: T) throws where T: StorageEntityType {
        throw Failure.noStorage
    }

    func delete<T>(_ entities: [T]) throws where T: StorageEntityType {
        throw Failure.noStorage
    }

    func deleteAll<T>(_ entityType: T.Type) throws where T: StorageEntityType {}
}

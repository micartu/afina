//
//  FetchManager.swift
//  Fetcher
//
//  Created by Michael Artuerhof on 18/11/2019.
//  Copyright © 2019 Michael Artuerhof. All rights reserved.
//

import CoreData
import Foundation

/// @mockable
public protocol FetchManagerProtocol: AnyObject {
    var delegate: FetchManagerDelegate? { get set }
    /// changes predicate on fetch request controller
    func change(predicate: NSPredicate)
    /// fetches all data from db
    func fetchData()
    /// returns converted from db object
    func objectAt(_ indexPath: IndexPath) -> Any
    /// retuns count of objects for the given section
    func objectsCountFor(section: Int) -> Int
}

public final class FetchManager<Type: NSFetchRequestResult>: NSObject,
    NSFetchedResultsControllerDelegate {
    public weak var delegate: FetchManagerDelegate? {
        didSet {
            if let delegate = delegate {
                delegates.append(WeakFetcherDelegate(wiki: delegate))
            }
        }
    }

    // in case someone uses the same instance of manager twice or more
    private var delegates = [WeakFetcherDelegate]()
    private let fetchedResultsController: NSFetchedResultsController<Type>
    private func apply(_ body: (FetchManagerDelegate?) -> Void) {
        delegates = delegates.filter { $0.wiki != nil }
        delegates.forEach { body($0.wiki) }
    }

    public init(fetchedResultsController: NSFetchedResultsController<Type>) {
        self.fetchedResultsController = fetchedResultsController
        super.init()
        fetchedResultsController.delegate = self
    }

    public func change(predicate: NSPredicate) {
        fetchedResultsController.fetchRequest.predicate = predicate
        do {
            try fetchedResultsController.performFetch()
        } catch {
            print("FetchManager: cannot performFetch on new predicate: \(predicate); error: \(error)")
        }
    }

    // MARK: NSFetchedResultsControllerDelegate

    public func controllerWillChangeContent(_: NSFetchedResultsController<NSFetchRequestResult>) {
        delegate?.beginBatchUpdate()
    }

    public func controllerDidChangeContent(_: NSFetchedResultsController<NSFetchRequestResult>) {
        delegate?.endBatchUpdate()
    }

    public func controller(
        _: NSFetchedResultsController<NSFetchRequestResult>,
        didChange anObject: Any,
        at indexPath: IndexPath?,
        for type: NSFetchedResultsChangeType,
        newIndexPath: IndexPath?
    ) {
        switch type {
        case .insert:
            guard let indexPath = newIndexPath else { fatalError("Index path should be not nil") }
            apply {
                $0?.make(change: .insert(index: indexPath), obj: anObject)
            }
        case .update:
            guard let indexPath = indexPath else { fatalError("Index path should be not nil") }
            apply {
                $0?.make(change: .update(index: indexPath), obj: anObject)
            }
        case .move:
            guard let indexPath = indexPath else { fatalError("Index path should be not nil") }
            guard let newIndexPath = newIndexPath else { fatalError("New index path should be not nil") }
            apply {
                $0?.make(change: .delete(index: indexPath), obj: nil)
                $0?.make(change: .insert(index: newIndexPath), obj: anObject)
            }
        case .delete:
            guard let indexPath = indexPath else { fatalError("Index path should be not nil") }
            apply {
                $0?.make(change: .delete(index: indexPath), obj: anObject)
            }
        @unknown default:
            fatalError("FetchManager: unknown NSFetchedResultsChangeType: \(type)")
        }
    }
}

// MARK: FetchManagerProtocol

extension FetchManager: FetchManagerProtocol {
    public func fetchData() {
        // call fetch request for receiving all needed data from db
        do {
            try fetchedResultsController.performFetch()
        } catch {
            fatalError("FetchManager: problems while fetching data from core data: \(error)")
        }
    }

    public func objectAt(_ indexPath: IndexPath) -> Any {
        return fetchedResultsController.object(at: indexPath)
    }

    public func objectsCountFor(section: Int) -> Int {
        guard let section = fetchedResultsController
            .sections?[section] else { return 0 }
        return section.numberOfObjects
    }
}

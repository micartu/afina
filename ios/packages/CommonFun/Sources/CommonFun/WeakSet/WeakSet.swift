//
//  WeakSet.swift
//
//
//  Created by Michael Artuerhof on 07.02.2022.
//

import Foundation

/// implements weak set links collection
public final class WeakSet<T>: NSObject {
    // MARK: Internal

    public var count: Int { weakStorage.count }
    public var isEmpty: Bool { weakStorage.allObjects.isEmpty }
    public var objects: [T] { weakStorage.allObjects.compactMap { $0 as? T } }

    public func add(_ object: T) {
        let link = object as AnyObject?
        if !weakStorage.contains(link) {
            weakStorage.add(link)
        }
    }

    public func remove(_ object: T) {
        let link = object as AnyObject?
        if weakStorage.contains(link) {
            weakStorage.remove(link)
        }
    }

    public func removeAllObjects() {
        weakStorage.removeAllObjects()
    }

    public func contains(_ object: T) -> Bool {
        weakStorage.contains(object as AnyObject?)
    }

    // MARK: Private

    private let weakStorage = NSHashTable<AnyObject>.weakObjects()
}

//
//  FetchManagerDelegate.swift
//
//
//  Created by Michael Artuerhof on 29.09.2022.
//

import Foundation

public protocol FetchManagerDelegate: AnyObject {
    func beginBatchUpdate()
    /// notifies about changes with object from CoreData if any
    func make(change: CellChangeType, obj: Any?)
    func endBatchUpdate()
}

public extension FetchManagerDelegate {
    func beginBatchUpdate() {}
    func endBatchUpdate() {}
}

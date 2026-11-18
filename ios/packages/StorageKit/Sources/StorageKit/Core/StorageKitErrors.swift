//
//  StorageKitErrors.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

struct StorageKitErrors {}

extension StorageKitErrors {
    /// Entity errors
    enum Entity: Error {
        /// This error is thrown when there is a CRUD operation request using a wrong entity type.
        /// Correct types:
        /// - Core Data: `NSManagedObject` subclasses
        /// - Realm: `Object` subclasses
        case wrongType
    }
}

extension StorageKitErrors {
    /// Context errors
    enum Context: Error {
        /// This error is thrown when there is a Storage operation request using a wrong context type.
        /// Correct types:
        /// - Core Data: `NSManagedObjectContext subclasses
        /// - Realm: `Realm` subclasses
        case wrongType
    }
}

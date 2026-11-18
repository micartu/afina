//
//  NSManagedObject+StorageEntityType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

extension NSManagedObject: StorageEntityType {
    public static var name: String {
        return description()
    }
}

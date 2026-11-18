//
//  EntityDescriptionType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

protocol EntityDescriptionType: AnyObject {
    static func insertNewObject(
        forEntityName entityName: String,
        into context: StorageWritableContext
    ) -> StorageEntityType
}

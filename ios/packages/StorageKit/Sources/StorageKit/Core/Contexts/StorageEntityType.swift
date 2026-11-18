//
//  StorageEntityType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

public protocol StorageEntityType: AnyObject {
    /**
         Name of the entity. By default it's the entity type name.
     */
    static var name: String { get }
}

//
//  PersistentStoreType.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

protocol PersistentStoreType: AnyObject {}

extension NSPersistentStore: PersistentStoreType {}

//
//  ContextQueue.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

class ContextQueue {
    weak var context: StorageContext?
    weak var queue: DispatchQueue?

    init(context: StorageContext, queue: DispatchQueue) {
        self.context = context
        self.queue = queue
    }
}

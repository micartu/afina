//
//  CoreDataObserver.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import CoreData

protocol CoreDataObserverDelegate: AnyObject {
    func contextDidSave(context: ManagedObjectContextType)
}

final class CoreDataObserver {
    weak var delegate: CoreDataObserverDelegate?

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(contextSave(_:)),
            name: NSNotification.Name.NSManagedObjectContextDidSave,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

private extension CoreDataObserver {
    @objc
    func contextSave(_ notification: Notification) {
        guard let moc = notification.object as? ManagedObjectContextType else { return }

        delegate?.contextDidSave(context: moc)
    }
}

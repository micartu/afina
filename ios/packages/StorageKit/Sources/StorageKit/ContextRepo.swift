//
//  ContextRepo.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

protocol ContextRepoType: AnyObject {
    init(cleaningTimerInterval: Double?)

    func store(context: StorageContext?, queue: DispatchQueue)
    func retrieveQueue(for context: StorageContext) -> DispatchQueue?
}

final class ContextRepo {
    var cleaningTimerInterval: Double = 3 * 60

    private var contextQueues: [String: ContextQueue]

    private var cleaningTimer = Timer()

    init(cleaningTimerInterval: Double? = nil) {
        contextQueues = [:]

        if let cleaningTimerInterval = cleaningTimerInterval {
            self.cleaningTimerInterval = cleaningTimerInterval
        }

        cleaningTimer = Timer.scheduledTimer(
            timeInterval: self.cleaningTimerInterval,
            target: self,
            selector: #selector(cleanNilReferences),
            userInfo: nil,
            repeats: true
        )
    }

    deinit {
        cleaningTimer.invalidate()
    }

    @objc
    private func cleanNilReferences() {
        contextQueues.lazy
            .filter { $1.context == nil || $1.queue == nil }
            .compactMap { $0.key }
            .forEach { contextQueues.removeValue(forKey: $0) }
    }
}

extension ContextRepo: ContextRepoType {
    func store(context: StorageContext?, queue: DispatchQueue) {
        if let context = context {
            contextQueues[context.identifier] = ContextQueue(context: context, queue: queue)
        }
    }

    func retrieveQueue(for context: StorageContext) -> DispatchQueue? {
        return contextQueues[context.identifier]?.queue
    }
}

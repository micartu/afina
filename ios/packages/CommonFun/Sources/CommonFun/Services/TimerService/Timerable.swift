//
//  Timerable.swift
//  Bork
//
//  Created by michael on 03.04.2021.
//  Copyright © 2021 Bork. All rights reserved.
//

import Foundation

public enum TimerType {
    case oneshot
    case repeating
}

/// @mockable
public protocol TimerableDelegate: AnyObject {
    func timerFired(_ id: String)
}

/// @mockable
public protocol Timerable {
    func subscribe(id: String, delegate: TimerableDelegate)
    func unsubscribe(id: String)
    func isRunning(id: String) -> Bool
    func startTimer(_ id: String, timeout: TimeInterval, type: TimerType)
    func startTimer(timeout: TimeInterval, type: TimerType, closure: @escaping () -> Void) -> String
    func stopTimer(_ id: String)
}

public extension Timerable {
    func startTimer(_ id: String, timeout: TimeInterval) {
        startTimer(id, timeout: timeout, type: .oneshot)
    }

    func startTimer(timeout: TimeInterval, closure: @escaping () -> Void) -> String {
        startTimer(timeout: timeout, type: .oneshot, closure: closure)
    }
}

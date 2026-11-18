//
//  TimerService.swift
//  Bork
//
//  Created by michael on 03.04.2021.
//  Copyright © 2021 Bork. All rights reserved.
//

import Foundation

public final class TimerService {
    public init() {}

    var delegates = [String: WeakTimerDelegate]()
    var closures = [String: () -> Void]()
    var timers = [String: Timer]()
    private let lock = NSRecursiveLock()

    deinit {
        lock.lock(); defer { lock.unlock() }
        for (_, timer) in timers {
            timer.invalidate()
        }
        timers.removeAll()
        delegates.removeAll()
        closures.removeAll()
    }
}

extension TimerService: Timerable {
    public func subscribe(id: String, delegate: TimerableDelegate) {
        lock.lock(); defer { lock.unlock() }
        delegates[id] = WeakTimerDelegate(timerDelegate: delegate)
        closures[id] = nil // Ensure mutual exclusivity to prevent double-firing
    }

    /// Subscribes a closure to be called when the timer fires.
    /// - Note: Ensure you capture `[weak self]` inside the closure to avoid retain cycles.
    public func startTimer(timeout: TimeInterval, type: TimerType, closure: @escaping () -> Void) -> String {
        let id = UUID().uuidString
        lock.lock()
        closures[id] = closure
        delegates[id] = nil // Ensure mutual exclusivity to prevent double-firing
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.startTimer(id, timeout: timeout, type: type)
        }
        return id
    }

    public func unsubscribe(id: String) {
        lock.lock(); defer { lock.unlock() }
        delegates[id] = nil
        closures[id] = nil
    }

    public func isRunning(id: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let timer = timers[id] {
            return timer.isValid
        }
        return false
    }

    public func startTimer(_ id: String, timeout: TimeInterval, type: TimerType) {
        runOnMainThread { [weak self] in
            guard let self = self else { return }

            if #available(iOS 10.0, *) {
                let timer = Timer.scheduledTimer(
                    withTimeInterval: timeout,
                    repeats: type == .repeating
                ) { [weak self] _ in
                    guard let self = self else { return }

                    // Safely capture the current state
                    lock.lock()
                    let closure = closures[id]
                    let weaky = delegates[id]
                    lock.unlock()

                    if let closure = closure {
                        closure()
                    } else if let delegate = weaky?.timerDelegate {
                        delegate.timerFired(id)
                    } else {
                        // No listener found, clean up automatically
                        unsubscribe(id: id)
                        stopTimer(id)
                    }

                    if type == .oneshot {
                        self.stopTimer(id)
                    }
                }

                lock.lock()
                safeStopTimer(id)
                timers[id] = timer
                lock.unlock()

                RunLoop.current.add(timer, forMode: .common)
            }
        }
    }

    public func stopTimer(_ id: String) {
        runOnMainThread { [weak self] in
            guard let self = self else { return }
            lock.lock()
            safeStopTimer(id)
            lock.unlock()
        }
    }
}

private extension TimerService {
    func safeStopTimer(_ id: String) {
        if let timer = timers[id] {
            timer.invalidate()
            timers[id] = nil
        }
        closures[id] = nil
    }
}

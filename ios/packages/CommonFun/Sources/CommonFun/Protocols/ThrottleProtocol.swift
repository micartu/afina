//
//  ThrottleProtocol.swift
//  CommonFun
//
//  Created by Alexey Vorobyov on 12.05.2026.
//

import Foundation

public enum ThrottleMode {
    /// execute immediately, then ignore calls during interval
    case leading
    /// execute latest action once per interval
    case trailing
}

/// Executes actions at most once per interval.
///
/// Unlike debounce, throttle continues executing
/// during continuous event streams.
public final class Throttler {
    private let queue: DispatchQueue
    private let stateQueue = DispatchQueue(label: "throttler.state")

    private var workItems: [String: DispatchWorkItem] = [:]
    private var lastExecution: [String: Date] = [:]
    private var pendingActions: [String: () -> Void] = [:]

    public init(
        queue: DispatchQueue = .global(qos: .userInitiated)
    ) {
        self.queue = queue
    }

    public func throttle(
        interval: TimeInterval = 0.5,
        key: String = #function,
        mode: ThrottleMode = .leading,
        callbackQueue: DispatchQueue = .main,
        action: @escaping () -> Void
    ) {
        stateQueue.sync {
            let now = Date()
            let lastDate = lastExecution[key] ?? .distantPast
            let elapsed = now.timeIntervalSince(lastDate)

            switch mode {
            case .leading:
                guard elapsed >= interval else {
                    return
                }
                lastExecution[key] = now
                callbackQueue.async {
                    action()
                }

            case .trailing:
                pendingActions[key] = action
                guard workItems[key] == nil else {
                    return
                }

                let workItem = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.stateQueue.sync {
                        let latestAction = self.pendingActions[key]
                        self.pendingActions[key] = nil
                        self.workItems[key] = nil
                        self.lastExecution[key] = Date()

                        guard let latestAction else {
                            return
                        }

                        callbackQueue.async {
                            latestAction()
                        }
                    }
                }

                workItems[key] = workItem
                queue.asyncAfter(
                    deadline: .now() + interval,
                    execute: workItem
                )
            }
        }
    }

    public func cancel(key: String) {
        stateQueue.sync {
            workItems[key]?.cancel()

            workItems[key] = nil
            pendingActions[key] = nil
            lastExecution[key] = nil
        }
    }

    public func cancelAll() {
        stateQueue.sync {
            workItems.values.forEach {
                $0.cancel()
            }

            workItems.removeAll()
            pendingActions.removeAll()
            lastExecution.removeAll()
        }
    }
}

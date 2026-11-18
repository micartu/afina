//
//  DebounceProtocol.swift
//
//
//  Created by Michael Artuerhof on 16.07.2024.
//

import Foundation

public protocol DebounceProtocol: AnyObject {
    var debounceQueue: DispatchQueue { get }
    var debounceActions: [String: DispatchWorkItem] { get set }
}

public extension DebounceProtocol {
    func debounce(
        interval: TimeInterval = 0.5,
        key: String = #file,
        action: @escaping () -> Void
    ) {
        debounceActions[key]?.cancel()
        let debounceAction = DispatchWorkItem {
            DispatchQueue.main.async {
                action()
            }
        }
        debounceQueue.asyncAfter(deadline: .now() + interval, execute: debounceAction)
        debounceActions[key] = debounceAction
    }

    func cancelAllDebounceTasks() {
        for (_, work) in debounceActions {
            work.cancel()
        }
        debounceActions.removeAll()
    }

    func cancellDebounceTask(key: String) {
        debounceActions[key]?.cancel()
        debounceActions[key] = nil
    }
}

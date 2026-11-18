//
//  NetworkMonitor.swift
//
//
//  Created by Evgeniy Smolyakov on 09.11.2021.
//

import Network
import SwiftUI

public protocol NetworkMonitorable {
    var status: Bool { get }
}

public class NetworkMonitor: ObservableObject, NetworkMonitorable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "Monitor")
    @Published public var status = true

    public init(notificationName: NSNotification.Name) {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if path.status == .satisfied {
                    self.status = true
                } else {
                    self.status = false
                    NotificationCenter.default.post(name: notificationName, object: nil)
                }
            }
        }
        monitor.start(queue: queue)
    }
}

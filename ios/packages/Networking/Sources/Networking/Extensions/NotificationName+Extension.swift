//
//  NotificationName+Extension.swift
//
//
//  Created by Michael Artuerhof on 08.06.2021.
//

import Foundation

private enum const {
    static let name = "ru.Bork.home.networking"
}

public extension Notification.Name {
    /// Used as a namespace for all `URLSessionTask` related notifications.
    enum Task {
        /// Posted when a `URLSessionTask` is resumed.
        /// The notification `object` contains the resumed `URLSessionTask`.
        public static let DidResume = Notification.Name(rawValue: const.name + ".name.task.didResume")

        /// Posted when a `URLSessionTask` is suspended.
        /// The notification `object` contains the suspended `URLSessionTask`.
        public static let DidSuspend = Notification.Name(rawValue: const.name + ".name.task.didSuspend")

        /// Posted when a `URLSessionTask` is cancelled.
        /// The notification `object` contains the cancelled `URLSessionTask`.
        public static let DidCancel = Notification.Name(rawValue: const.name + ".name.task.didCancel")

        /// Posted when a `URLSessionTask` is completed.
        /// The notification `object` contains the completed `URLSessionTask`.
        public static let DidComplete = Notification.Name(rawValue: const.name + ".name.task.didComplete")
    }
}

// MARK: -

public extension Notification {
    /// Used as a namespace for all `Notification` user info dictionary keys.
    enum Key {
        /// User info dictionary key representing the `URLSessionTask` associated with the notification.
        public static let Task = const.name + ".notification.key.task"

        /// User info dictionary key representing the responseData associated with the notification.
        public static let ResponseData = const.name + ".notification.key.responseData"
    }
}

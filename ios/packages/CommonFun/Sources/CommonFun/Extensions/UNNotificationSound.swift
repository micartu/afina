//
//  UNNotificationSound.swift
//  Bork
//
//  Created by Alexey Vorobyov on 31.01.2025.
//
import UserNotifications

extension UNNotificationSound {
    public static var borkNotification: UNNotificationSound {
        UNNotificationSound(
            named: UNNotificationSoundName(rawValue: "bork_notification.caf")
        )
    }
}

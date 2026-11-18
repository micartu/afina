//
//  Int+Seconds.swift
//
//
//  Created by Sergei on 01.02.2024.
//

import Foundation

public extension Int {
    func formatTime(shouldShowRemainText: Bool) -> String {
        let hours = self / 3600
        let minutes = (self % 3600) / 60
        let remainingSeconds = self % 60

        let hoursString = String.choosePluralForm(
            byNumber: hours,
            one: "device.hours_one".localized,
            two: "device.hours_two".localized,
            many: "device.hours_many".localized
        )

        let minutesString = String.choosePluralForm(
            byNumber: minutes,
            one: "device.minutes_one".localized,
            two: "device.minutes_two".localized,
            many: "device.minutes_many".localized
        )

        let secondsString = String.choosePluralForm(
            byNumber: remainingSeconds,
            one: "device.seconds_one".localized,
            two: "device.seconds_two".localized,
            many: "device.seconds_many".localized
        )

        var timeString = ""

        if hours > 0 {
            if shouldShowRemainText {
                timeString += " \(remainMascText(for: hours))"
            }

            timeString += " \(hours) \(hoursString)"
            if minutes > 0 {
                timeString += " \(minutes) \(minutesString)"
            }
        } else if minutes > 0 {
            if shouldShowRemainText {
                timeString += " \(remainFemText(for: minutes))"
            }

            timeString += " \(minutes) \(minutesString)"
        } else {
            if shouldShowRemainText {
                timeString += " \(remainFemText(for: remainingSeconds))"
            }

            timeString += " \(remainingSeconds) \(secondsString)"
        }

        return timeString
    }

    func shortFormatTime() -> String {
        let hours = self / 3600
        let minutes = (self % 3600) / 60

        var components: [String] = []

        if hours > 0 {
            components.append("\(hours) " + "devcom.hours_short".localized)
        }

        if minutes > 0 || hours == 0 {
            components.append("\(minutes) " + "smarthome.recipes_detail_min".localized)
        }

        return components.joined(separator: " ")
    }

    private func remainMascText(for hour: Int) -> String {
        String.choosePluralForm(
            byNumber: hour,
            one: "common.remain_masc_one".localized,
            two: "common.remain_masc_two".localized,
            many: "common.remain_masc_many".localized
        )
    }

    private func remainFemText(for time: Int) -> String {
        String.choosePluralForm(
            byNumber: time,
            one: "common.remain_fem_one".localized,
            two: "common.remain_fem_two".localized,
            many: "common.remain_fem_many".localized
        )
    }
}

//
//  ShortFormattedTime.swift
//
//
//  Created by Michael Artuerhof on 16.02.2022.
//

import Foundation

public func shortFormatted(time: Int) -> String {
    let minutes = time / 60
    let hours = minutes / 60
    let seconds = time % 60
    let stime: String
    if hours > 24 {
        let days = hours / 24
        return concat(
            days,
            String.choosePluralForm(
                byNumber: days,
                one: "device.day_one".localized,
                two: "device.days_two".localized,
                many: "device.days_many".localized
            )
        )
    } else if minutes > 60 {
        return concat(
            hours,
            String.choosePluralForm(
                byNumber: hours,
                one: "device.hours_one".localized,
                two: "device.hours_two".localized,
                many: "device.hours_many".localized
            )
        )
    } else {
        stime = String(format: "%02d:%02d", minutes, seconds)
    }
    return stime
}

private func concat(_ digit: Int, _ descr: String) -> String {
    "\(digit) \(descr)"
}

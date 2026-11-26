//
//  StatisticsFormat.swift
//  Afina
//

import Foundation

/// Number formatting shared by the platform specific statistics layouts.
enum StatisticsFormat {
    static func amount(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = (value == value.rounded()) ? 0 : 2
        formatter.groupingSeparator = " "
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

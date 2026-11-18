//
//  UserAgent.swift
//
//
//  Created by Michael Artuerhof on 20.10.2021.
//

import SwiftUI

public enum UserAgent {
    public static var appName: String {
        "afina-app-ios"
    }

    public static var userAgent: String {
        "\(appName)/\(applicationVersion) (\(systemName) \(systemVersion))"
    }

    public static var applicationVersion: String {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            var ver = "\(version)"
            if let bv = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
                ver += ".\(bv)"
            }
            return ver
        } else {
            return ""
        }
    }

    static var systemName: String {
#if os(iOS) || os(xrOS)
        UIDevice.current.systemName
#else
        "macOS"
#endif
    }

    static var systemVersion: String {
#if os(iOS) || os(xrOS)
        UIDevice.current.systemVersion
#else
        ProcessInfo.processInfo.operatingSystemVersionString
#endif
    }
}

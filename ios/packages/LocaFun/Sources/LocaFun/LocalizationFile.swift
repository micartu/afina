//
//  LocalizationFile.swift
//
//
//  Created by Michael Artuerhof on 23.07.2024.
//

import Foundation

/// static localization which is avail for the mobile client
public enum LocalizationFile: String, Codable {
    case en
    case ru
    case uz
    case base = "Base"

    public var excludeBase: LocalizationFile {
        if self == .base {
            return .ru
        }
        return self
    }
}

public extension LocalizationFile {
    var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    private var localeIdentifier: String {
        switch self {
        case .en:
            return "en_US"
        case .ru:
            return "ru_RU"
        case .uz:
            return "uz_UZ"
        case .base:
            return "ru_RU"
        }
    }
}

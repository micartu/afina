//
//  L10n.swift
//  Afina
//
//  Lookup of the UI strings.
//
//  The strings live in `Resources/Localizable.xcstrings`, which the build turns
//  into `en.lproj` / `ru.lproj` inside the app bundle.
//
//  The interface language can be overridden at runtime from the Statistics tab,
//  so every lookup goes through ``bundle``: the `.lproj` of the picked language,
//  or `.main` when the app follows the system. `Text("key")` would bypass that,
//  which is why the views call ``text(_:)`` instead.
//
//  Keys are semantic (`statistics.lastSync`), not English text: the compiler
//  derives symbols from the catalog, and symbol generation rejects keywords
//  (`Type`) and keys that differ only by punctuation (`Sign out` / `Sign out?`).
//

import Caching
import Foundation
import SwiftUI

enum L10n {
    /// the bundle the lookups resolve against, switched by ``LanguagePreferences``
    private(set) static var bundle: Bundle = .main

    /// Points the lookups at the `.lproj` of `identifier`, `nil` follows the system.
    static func setOverride(_ identifier: String?) {
        guard let identifier,
              let path = Bundle.main.path(forResource: identifier, ofType: "lproj"),
              let localized = Bundle(path: path)
        else {
            bundle = .main
            return
        }
        bundle = localized
    }

    /// the translation of `key`, or `key` when the catalog has no entry for it
    static func t(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    /// plural aware variant: the entry holds the number placeholder of `count`
    static func t(_ key: String, count: Int) -> String {
        String(format: t(key), count)
    }

    /// a localized SwiftUI text: the counterpart of `Text("key")` that honours
    /// the interface language override
    static func text(_ key: String) -> Text {
        Text(verbatim: t(key))
    }
}

// MARK: - Titles of the value types

/// `TransactionKind.title` is the English value the API service exchanges, so
/// the name a person sees is a separate, localized property.
extension TransactionKind {
    var localizedTitle: String {
        switch self {
        case .income: return L10n.t("transactionKind.income")
        case .expense: return L10n.t("transactionKind.expense")
        case .transfer: return L10n.t("transactionKind.transfer")
        }
    }
}

extension AccountKind {
    var localizedTitle: String {
        switch self {
        case .checking: return L10n.t("accountKind.checking")
        case .savings: return L10n.t("accountKind.savings")
        case .cash: return L10n.t("accountKind.cash")
        case .creditCard: return L10n.t("accountKind.creditCard")
        case .investment: return L10n.t("accountKind.investment")
        }
    }
}
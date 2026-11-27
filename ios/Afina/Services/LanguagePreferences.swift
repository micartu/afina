//
//  LanguagePreferences.swift
//  Afina
//

import Combine
import Foundation
import KeyValueStorage

/// The interface language picked in the Statistics tab.
///
/// The app follows the system language by default. A pick overrides it for the
/// whole app without a relaunch: every lookup goes through ``L10n/bundle``, which
/// points at the `.lproj` of the picked language. SwiftUI string literals are
/// resolved by `L10n.text(_:)` for the same reason -- a plain `Text("key")` would
/// always use the system language.
final class LanguagePreferences: ObservableObject {
    /// One picker entry. `identifier` is `nil` for "follow the system".
    struct Option: Identifiable, Hashable {
        let identifier: String?
        let titleKey: String

        var id: String { identifier ?? "system" }
    }

    static let options: [Option] = [
        Option(identifier: nil, titleKey: "statistics.language.system"),
        Option(identifier: "en", titleKey: "statistics.language.english"),
        Option(identifier: "ru", titleKey: "statistics.language.russian"),
    ]

    /// The stored pick; `nil` means "follow the system".
    @Published
    private(set) var languageIdentifier: String?

    private let container: KeyValueContainer<String>

    init(storage: KeyValueStorageService) {
        container = KeyValueContainer(storage: storage, key: "afina.interface.language")
        // An empty stored value is the "follow the system" pick.
        languageIdentifier = container.value.flatMap { $0.isEmpty ? nil : $0 }
        L10n.setOverride(languageIdentifier)
    }

    func select(_ identifier: String?) {
        guard identifier != languageIdentifier else { return }
        languageIdentifier = identifier
        container.value = identifier ?? ""
        L10n.setOverride(identifier)
    }
}
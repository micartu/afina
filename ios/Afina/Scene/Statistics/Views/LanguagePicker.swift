//
//  LanguagePicker.swift
//  Afina
//

import SwiftUI

/// System / English / Russian, the choice stored by ``LanguagePreferences``.
///
/// The labels go through `L10n.text` rather than `Text("key")`: the row names
/// must follow the override bundle, not the system language.
struct LanguagePicker: View {
    let selected: String?
    let onSelect: (String?) -> Void

    var body: some View {
        Picker("statistics.language", selection: Binding(
            get: { selected },
            set: { onSelect($0) }
        )) {
            ForEach(LanguagePreferences.options) { option in
                L10n.text(option.titleKey).tag(option.identifier)
            }
        }
        .accessibilityIdentifier("statistics.language")
    }
}

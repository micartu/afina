//
//  SettingsView.swift
//  Afina
//

import Caching
import SwiftUI

/// The settings tab: the sync options and the interface language.
///
/// Those two groups used to sit in ``StatisticsView``; they moved here so the
/// statistics tab only reports the cache contents.
struct SettingsView: View {
    @ObservedObject var store: SettingsViewStore
    @ObservedObject var language: LanguagePreferences

    var body: some View {
#if os(macOS)
        // macOS has no grouped Form: the tab draws its own cards instead.
        SettingsMacLayout(store: store, language: language)
#else
        Form {
            Section("settings.account") {
                if let user = store.state.user {
                    HStack {
                        Text("settings.signedInAs")
                        Spacer()
                        Text(user)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .accessibilityIdentifier("settings.signedInAs")
                }

                Button("settings.signOut", role: .destructive) {
                    store.send(.logoutTapped)
                }
                .accessibilityIdentifier("settings.logout")
            }

            Section {
                Toggle("settings.syncWithCloud", isOn: Binding(
                    get: { store.syncEnabled },
                    set: { store.send(.syncToggled($0)) }
                ))
                .accessibilityIdentifier("settings.syncToggle")

                HStack {
                    Text("settings.lastSync")
                    Spacer()
                    Text(lastSyncText)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
                .font(.subheadline)

                Button {
                    store.send(.syncNowTapped)
                } label: {
                    HStack {
                        if store.state.isSyncing {
                            ProgressView()
                        }
                        Text(store.state.isSyncing ? L10n.t("settings.syncing") : L10n.t("settings.syncNow"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(store.state.isSyncing)
                .accessibilityIdentifier("settings.syncNow")
            } header: {
                Text("settings.sync")
            } footer: {
                Text("settings.syncHint")
            }

            Section("settings.language") {
                LanguagePicker(selected: language.languageIdentifier) { language.select($0) }
            }

            Section {
                Picker("settings.importProvider", selection: Binding(
                    get: { store.state.importProvider },
                    set: { store.send(.importProviderChanged($0)) }
                )) {
                    ForEach(ImportProvider.allCases) { provider in
                        Text(verbatim: provider.title).tag(provider)
                    }
                }
                .accessibilityIdentifier("settings.importProvider")

                Button {
                    store.send(.importTapped)
                } label: {
                    HStack {
                        if store.state.isReadingImportFile {
                            ProgressView()
                        }
                        Text(store.state.isReadingImportFile
                            ? L10n.t("settings.importing")
                            : L10n.t("settings.importData"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(store.state.isReadingImportFile)
                .accessibilityIdentifier("settings.importData")
            } header: {
                Text("settings.import")
            } footer: {
                Text("settings.importHint")
            }

            // last: everything above is reversible, this is not
            Section {
                Button(role: .destructive) {
                    store.send(.deleteDataTapped)
                } label: {
                    HStack {
                        if store.state.isDeletingData {
                            ProgressView()
                        }
                        Text(store.state.isDeletingData
                            ? L10n.t("settings.deletingData")
                            : L10n.t("settings.deleteData"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(store.state.isDeletingData)
                .accessibilityIdentifier("settings.deleteData")
            } header: {
                Text("settings.data")
            } footer: {
                Text("settings.deleteDataHint")
            }
        }
        .onAppear { store.send(.appeared) }
        .fileImporter(
            isPresented: Binding(
                get: { store.state.isPickingImportFile },
                set: { if !$0 { store.send(.importCancelled) } }
            ),
            allowedContentTypes: store.state.importProvider.contentTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else {
                    store.send(.importCancelled)
                    return
                }
                store.send(.importFilePicked(url))
            case .failure:
                store.send(.importCancelled)
            }
        }
        .navigationTitle(L10n.t("tab.settings"))
#endif
    }

    private var lastSyncText: String {
        store.state.lastSync.map {
            $0.formatted(date: .abbreviated, time: .shortened)
        } ?? L10n.t("common.never")
    }
}

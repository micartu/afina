//
//  SettingsMacLayout.swift
//  Afina
//

#if os(macOS)

import AppKit
import Caching
import SwiftUI

/// macOS presentation of the settings tab, the counterpart of
/// ``StatisticsMacLayout``: inset cards with tinted section headers instead of
/// the flat column a macOS `Form` renders.
struct SettingsMacLayout: View {
    @ObservedObject var store: SettingsViewStore
    @ObservedObject var language: LanguagePreferences

    private let cardBackground = Color(nsColor: .controlBackgroundColor)
    private let windowBackground = Color(nsColor: .windowBackgroundColor)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                accountSection
                syncSection
                importSection
                languageSection
                dataSection
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(windowBackground)
        .navigationTitle(L10n.t("tab.settings"))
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
    }
}

// MARK: - Sections

private extension SettingsMacLayout {
    @ViewBuilder var accountSection: some View {
        card("settings.account", systemImage: "person.crop.circle", tint: .purple) {
            if let user = store.state.user {
                row(
                    "settings.signedInAs",
                    value: user,
                    systemImage: "person.crop.circle",
                    tint: .purple
                )
                rowDivider
            }

            Button {
                store.send(.logoutTapped)
            } label: {
                HStack(spacing: 10) {
                    badge(systemImage: "rectangle.portrait.and.arrow.right", tint: .red)
                    Text("settings.signOut")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.red)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.logout")
        }
    }

    @ViewBuilder var syncSection: some View {
        card("settings.sync", systemImage: "arrow.triangle.2.circlepath", tint: .accentColor) {
            HStack(spacing: 10) {
                badge(systemImage: "icloud", tint: .accentColor)
                Text("settings.syncWithCloud")
                    .font(.system(size: 13))
                Spacer(minLength: 16)
                Toggle("settings.syncWithCloud", isOn: Binding(
                    get: { store.syncEnabled },
                    set: { store.send(.syncToggled($0)) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityIdentifier("settings.syncToggle")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            rowDivider

            row(
                "settings.lastSync",
                value: lastSyncText,
                systemImage: "clock",
                tint: .secondary
            )

            rowDivider

            Button {
                store.send(.syncNowTapped)
            } label: {
                HStack(spacing: 10) {
                    if store.state.isSyncing {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 22, height: 22)
                    } else {
                        badge(systemImage: "arrow.triangle.2.circlepath", tint: .accentColor)
                    }
                    Text(store.state.isSyncing ? L10n.t("settings.syncing") : L10n.t("settings.syncNow"))
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.state.isSyncing)
            .accessibilityIdentifier("settings.syncNow")

            rowDivider

            Text("settings.syncHint")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
    }

    @ViewBuilder var importSection: some View {
        card("settings.import", systemImage: "square.and.arrow.down", tint: .teal) {
            HStack(spacing: 10) {
                badge(systemImage: "building.columns", tint: .teal)
                Text("settings.importProvider")
                    .font(.system(size: 13))
                Spacer(minLength: 16)
                Picker("settings.importProvider", selection: Binding(
                    get: { store.state.importProvider },
                    set: { store.send(.importProviderChanged($0)) }
                )) {
                    ForEach(ImportProvider.allCases) { provider in
                        Text(verbatim: provider.title).tag(provider)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 180)
                .accessibilityIdentifier("settings.importProvider")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            rowDivider

            Button {
                store.send(.importTapped)
            } label: {
                HStack(spacing: 10) {
                    if store.state.isReadingImportFile {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 22, height: 22)
                    } else {
                        badge(systemImage: "square.and.arrow.down", tint: .teal)
                    }
                    Text(store.state.isReadingImportFile
                        ? L10n.t("settings.importing")
                        : L10n.t("settings.importData"))
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.state.isReadingImportFile)
            .accessibilityIdentifier("settings.importData")

            rowDivider

            Text("settings.importHint")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
    }

    @ViewBuilder var languageSection: some View {
        card("settings.language", systemImage: "globe", tint: .indigo) {
            LanguagePicker(selected: language.languageIdentifier) { language.select($0) }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
    }

    /// Last card: everything above is reversible, this is not.
    @ViewBuilder var dataSection: some View {
        card("settings.data", systemImage: "trash", tint: .red) {
            Button {
                store.send(.deleteDataTapped)
            } label: {
                HStack(spacing: 10) {
                    if store.state.isDeletingData {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 22, height: 22)
                    } else {
                        badge(systemImage: "trash", tint: .red)
                    }
                    Text(store.state.isDeletingData
                        ? L10n.t("settings.deletingData")
                        : L10n.t("settings.deleteData"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.red)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.state.isDeletingData)
            .accessibilityIdentifier("settings.deleteData")

            rowDivider

            Text("settings.deleteDataHint")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
    }
}

// MARK: - Building blocks

private extension SettingsMacLayout {
    /// Section header + inset rounded card, the macOS counterpart of a grouped
    /// `Form` section.
    @ViewBuilder func card<Content: View>(
        _ title: LocalizedStringKey,
        systemImage: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
                    .textCase(.uppercase)
                    .tracking(0.6)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.leading, 12)

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
    }

    @ViewBuilder func row(
        _ title: LocalizedStringKey,
        value: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 10) {
            badge(systemImage: systemImage, tint: tint)

            Text(title)
                .font(.system(size: 13))

            Spacer(minLength: 16)

            Text(value)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder func badge(systemImage: String, tint: Color) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 22, height: 22)
            .background(tint.opacity(0.15), in: Circle())
    }

    /// Separator indented past the leading badge, like the iOS grouped rows.
    @ViewBuilder var rowDivider: some View {
        Divider()
            .padding(.leading, 46)
    }

    var lastSyncText: String {
        store.state.lastSync.map {
            $0.formatted(date: .abbreviated, time: .shortened)
        } ?? L10n.t("common.never")
    }
}

#endif
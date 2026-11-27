//
//  TabBarView.swift
//  Afina
//

import SwiftUI

struct TabBarView: View {
    @StateObject private var coordinator: TabBarCoordinator
    /// the titles are resolved here, so the bar follows a language change
    @ObservedObject var language: LanguagePreferences

    init(coordinator: TabBarCoordinator, language: LanguagePreferences) {
        _coordinator = StateObject(wrappedValue: coordinator)
        self.language = language
    }

    var body: some View {
        TabView(selection: $coordinator.selectedTab) {
            CoordinatedView(coordinator.startCoordinator)
                .tabItem {
                    Label(TabBarItem.start.title, systemImage: TabBarItem.start.image)
                }
                .tag(TabBarItem.start)

            CoordinatedView(coordinator.accountsCoordinator)
                .tabItem {
                    Label(TabBarItem.accounts.title, systemImage: TabBarItem.accounts.image)
                }
                .tag(TabBarItem.accounts)

            CoordinatedView(coordinator.statisticsCoordinator)
                .tabItem {
                    Label(TabBarItem.statistics.title, systemImage: TabBarItem.statistics.image)
                }
                .tag(TabBarItem.statistics)

            CoordinatedView(coordinator.settingsCoordinator)
                .tabItem {
                    Label(TabBarItem.settings.title, systemImage: TabBarItem.settings.image)
                }
                .tag(TabBarItem.settings)
        }
    }
}
//
//  TabBarView.swift
//  Afina
//

import SwiftUI

struct TabBarView: View {
    @StateObject private var coordinator: TabBarCoordinator

    init(coordinator: TabBarCoordinator) {
        _coordinator = StateObject(wrappedValue: coordinator)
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
        }
    }
}

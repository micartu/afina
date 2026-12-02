//
//  AppCoordinator.swift
//  Afina
//

import Combine
import AfinaNet
import SwiftUI

/// Root coordinator: shows the login screen until the user has a session,
/// then hands control over to the tab bar flow.
final class AppCoordinator: ObservableObject {
    private var cancellables = Set<AnyCancellable>()
    private var tabBarCoordinator: TabBarCoordinator?
    private var loginCoordinator: LoginCoordinator?
    /// Shown over the tab bar when the stored session cannot be refreshed.
    /// Published: the sheet binding is driven by this property, so a plain `var`
    /// would leave the login screen invisible.
    @Published private var reLoginCoordinator: LoginCoordinator?

    private let component: AppComponent

    /// the interface language picked in the Settings tab
    let language: LanguagePreferences

    @Published
    var isOnboarding = true

    /// What SwiftUI resolves its string literals against. SwiftUI reads the
    /// locale from the environment, so the root view publishes this one.
    var interfaceLocale: Locale {
        guard let identifier = language.languageIdentifier else {
            return .autoupdatingCurrent
        }
        return Locale(identifier: identifier)
    }

    @MainActor
    @ViewBuilder
    var rootView: some View {
        if isOnboarding {
            if let loginCoordinator {
                CoordinatedView(loginCoordinator)
            }
        } else if let tabBarCoordinator {
            TabBarView(coordinator: tabBarCoordinator, language: language)
                .sheet(
                    isPresented: Binding(
                        get: { self.reLoginCoordinator != nil },
                        set: { if !$0 { self.reLoginCoordinator = nil } }
                    ),
                    content: {
                        if let coordinator = self.reLoginCoordinator {
                            CoordinatedView(coordinator)
                        }
                    }
                )
        }
    }

    init(component: AppComponent = AppComponent()) {
        self.component = component
        self.language = component.languagePreferences
        // `LanguagePreferences` changes the session wide look, not just the
        // Settings tab: republish so the root view rebuilds with the new locale.
        component.languagePreferences.objectWillChange
            .sink { [weak self] _ in
                guard let self else { return }
                self.objectWillChange.send()
                DispatchQueue.main.async { self.objectWillChange.send() }
            }
            .store(in: &cancellables)
        // the demo data also skips the login screen: there is no backend to sign in to
        isOnboarding = component.authService.restore() == nil
            && !DebugSeeder.isEnabled
            && !DebugSeeder.isSelfTest
            && !DebugSeeder.isSyncProbe
        if isOnboarding {
            makeLoginFlow()
        } else {
            makeTabBarFlow()
        }
        seedDemoDataIfNeeded()
        observeSessionExpiry()
    }
}

// MARK: - Factory

private extension AppCoordinator {
    func makeLoginFlow() {
        guard loginCoordinator == nil else { return }
        let coordinator = LoginCoordinator(auth: component.authService)
        loginCoordinator = coordinator
        coordinator.eventPublisher
            .sink { [weak self] event in
                switch event {
                case .loggedIn:
                    self?.finishLogin()
                case .cancelled:
                    // the first sign-in has no way back: there is no cached data yet
                    break
                }
            }
            .store(in: &cancellables)
    }

    func finishLogin() {
        loginCoordinator = nil
        isOnboarding = false
        makeTabBarFlow()
    }

    /// The tokens could not be refreshed: keep the cached data on screen and ask
    /// for the password again in a separate window instead of throwing the user
    /// back to the very first screen.
    func observeSessionExpiry() {
        // `AuthService` posts from whatever queue the request finished on
        NotificationCenter.default
            .publisher(for: AuthService.sessionExpiredNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { @MainActor in self?.presentReLogin() }
            }
            .store(in: &cancellables)
    }

    @MainActor
    func presentReLogin() {
        guard !isOnboarding, reLoginCoordinator == nil else { return }
        let coordinator = LoginCoordinator(auth: component.authService, isReLogin: true)
        coordinator.eventPublisher
            .sink { [weak self] event in
                switch event {
                case .loggedIn:
                    // the session works again: cached screens can talk to the API
                    self?.reLoginCoordinator = nil
                case .cancelled:
                    self?.reLoginCoordinator = nil
                }
            }
            .store(in: &cancellables)
        reLoginCoordinator = coordinator
    }

    @MainActor
    func makeTabBarFlow() {
        let coordinator = TabBarCoordinator(
            cache: component.financeCache,
            api: component.financeApiService,
            sync: component.syncService,
            preferences: component.syncPreferences,
            language: component.languagePreferences,
            auth: component.authService
        )
        tabBarCoordinator = coordinator
        coordinator.eventPublisher
            .sink { [weak self] event in
                switch event {
                case .logout:
                    self?.logout()
                }
            }
            .store(in: &cancellables)
    }

    func seedDemoDataIfNeeded() {
        if DebugSeeder.isSyncProbe {
            let auth = component.authService
            let sync = component.syncService
            let cache = component.financeCache
            Task {
                await DebugSeeder.runSyncProbe(auth: auth, sync: sync, cache: cache)
                await MainActor.run { self.tabBarCoordinator?.reloadAll() }
            }
            return
        }

        guard DebugSeeder.isEnabled || DebugSeeder.isSelfTest else { return }
        let cache = component.financeCache
        Task {
            await DebugSeeder.seedIfNeeded(cache: cache)
            if DebugSeeder.isSelfTest {
                await DebugSeeder.runSelfTest(cache: cache)
            }
            if DebugSeeder.isImportProbe {
                await DebugSeeder.runImportProbe(cache: cache)
            }
            await MainActor.run {
                self.tabBarCoordinator?.reloadAll()
            }
        }
    }

    func logout() {
        component.authService.logout()
        tabBarCoordinator = nil
        isOnboarding = true
        makeLoginFlow()
    }
}

// MARK: - testing

#if DEBUG
extension AppCoordinator {
    /// the tests start from a signed in app without driving the login screen
    @MainActor
    func skipLoginForTesting() {
        loginCoordinator = nil
        isOnboarding = false
    }

    var isReLoginPresented: Bool {
        reLoginCoordinator != nil
    }

    var reLoginForTesting: LoginCoordinator? {
        reLoginCoordinator
    }

    @MainActor
    func dismissReLoginForTesting() {
        reLoginCoordinator = nil
    }

    /// the same entry point the expiry notification uses
    @MainActor
    func expireSessionForTesting() {
        presentReLogin()
    }
}
#endif

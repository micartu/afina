//
//  SettingsViewStoreTests.swift
//  AfinaTests
//
//  The signed in user and the sign-out button moved from the Statistics tab to
//  the Settings tab. The store is where the move can be checked without a UI:
//  it reads the session for the name and hands the confirmed sign-out to the
//  coordinator.
//

@testable import Afina
import AfinaNet
import Caching
import Combine
import KeyValueStorage
import SwiftUI
import XCTest

final class SettingsViewStoreTests: XCTestCase {
    /// Counts the sign-outs the coordinator forwards to the tab bar.
    private final class LogoutRecorder {
        private(set) var count = 0

        func record(_ event: SettingsCoordinatorEvent) {
            if case .logout = event { count += 1 }
        }
    }

    @MainActor
    func testTheStoreShowsTheSignedInUser() {
        let auth = makeAuth(user: LoggedInUser(login: "dmitry", email: "d@example.com", name: "Dmitry"))

        XCTAssertEqual(makeStore(auth: auth).state.user, "Dmitry", "the account card has no name to show")
    }

    @MainActor
    func testTheStorePrefersTheLoginWhenTheSessionHasNoName() {
        let auth = makeAuth(user: LoggedInUser(login: "dmitry", email: nil, name: nil))

        XCTAssertEqual(makeStore(auth: auth).state.user, "dmitry", "the account card would be empty")
    }

    @MainActor
    func testWithoutASessionThereIsNoUserRow() {
        XCTAssertNil(makeStore(auth: makeAuth()).state.user, "the account card would show an empty name")
    }

    @MainActor
    func testSignOutAsksForConfirmationFirst() {
        let coordinator = makeCoordinator()
        let recorder = LogoutRecorder()
        let subscription = coordinator.eventPublisher.sink { recorder.record($0) }
        defer { subscription.cancel() }

        makeStore(auth: makeAuth(), coordinator: coordinator).send(.logoutTapped)

        // the session is still alive until the user confirms
        XCTAssertNotNil(coordinator.navigationController.alertPath.alert, "the sign-out is not confirmed")
        XCTAssertEqual(recorder.count, 0, "the session was dropped without a confirmation")
    }

    @MainActor
    func testTheConfirmedSignOutReachesTheRoot() {
        let coordinator = makeCoordinator()
        let recorder = LogoutRecorder()
        let subscription = coordinator.eventPublisher.sink { recorder.record($0) }
        defer { subscription.cancel() }

        let store = makeStore(auth: makeAuth(), coordinator: coordinator)
        store.send(.logoutTapped)

        // the destructive button is the one that ends the session
        let alert = coordinator.navigationController.alertPath.alert as? CustomAlert
        let destructive = alert?.buttons.first { $0.role == .destructive }
        XCTAssertNotNil(destructive, "the confirmation offers no way to sign out")
        destructive?.action()

        XCTAssertEqual(recorder.count, 1, "the confirmed sign-out never left the settings tab")
    }
}

// MARK: - Helpers

private extension SettingsViewStoreTests {
    /// A real service over an in-memory token store: the store reads
    /// `currentUser` from it, so faking the service itself is not needed.
    func makeAuth(user: LoggedInUser? = nil) -> AuthService {
        let store = InMemoryTokenStore()
        store.user = user
        store.token = AuthToken(accessToken: "test", refreshToken: nil, tokenType: "Bearer", expiresAt: nil)
        return AuthService(config: .local, store: store)
    }

    @MainActor
    func makeCoordinator() -> SettingsCoordinator {
        SettingsCoordinator(
            sync: makeSync(),
            preferences: SyncPreferences(storage: makeStorage()),
            language: LanguagePreferences(storage: makeStorage()),
            auth: makeAuth(),
            cache: makeCache(),
            api: makeApi()
        )
    }

    @MainActor
    func makeStore(auth: AuthService, coordinator: SettingsCoordinator? = nil) -> SettingsViewStore {
        SettingsViewStore(
            coordinator: coordinator ?? makeCoordinator(),
            sync: makeSync(),
            preferences: SyncPreferences(storage: makeStorage()),
            auth: auth,
            cache: makeCache(),
            api: makeApi()
        )
    }

    func makeCache() -> FinanceCache {
        CoreDataFinanceCache(storage: Caching.Module.initializeInMemory())
    }

    func makeSync() -> SyncService {
        SyncService(cache: makeCache(), remote: FailingRemote())
    }

    /// The import section of the settings only needs a service to hand to the
    /// review screen, so a service over the local configuration is enough.
    func makeApi() -> FinanceApiService {
        FinanceApiService(config: .local, auth: makeAuth())
    }

    /// A throwaway suite per test, so the stored switches stay untouched.
    func makeStorage() -> KeyValueStorageService {
        KeyValueStorage(suiteName: "afina.tests.\(UUID().uuidString)")!
    }
}

/// The tests never sync, the remote only has to exist.
private final class FailingRemote: FinanceRemoteService, @unchecked Sendable {
    func fetchAccounts() async throws -> [FinanceAccount] { [] }
    func fetchUsers() async throws -> [FinanceUser] { [] }
    func fetchCategories() async throws -> [FinanceCategory] { [] }
    func fetchTransactions() async throws -> [FinanceTransaction] { [] }
    func create(_ transaction: FinanceTransaction) async throws -> FinanceTransaction { transaction }
    func update(_ transaction: FinanceTransaction) async throws -> FinanceTransaction { transaction }
    func deleteTransaction(id: String) async throws {}
}

private final class InMemoryTokenStore: AuthTokenStoring {
    var token: AuthToken?
    var user: LoggedInUser?

    func clear() {
        token = nil
        user = nil
    }
}
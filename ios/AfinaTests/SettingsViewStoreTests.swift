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

    // MARK: - deleting data

    @MainActor
    func testDeletingDataAsksWhatHasToGo() async {
        let coordinator = makeCoordinator()
        let cache = makeCache()
        let remote = WiperSpy()
        let store = makeStore(auth: makeAuth(), coordinator: coordinator, cache: cache, remote: remote)
        await seed(cache)

        store.send(.deleteDataTapped)

        // nothing is deleted before the user picked one of the two options
        let alert = coordinator.navigationController.alertPath.alert as? CustomAlert
        XCTAssertEqual(alert?.buttons.filter { $0.role == .destructive }.count, 2,
                       "the confirmation does not offer both choices")
        XCTAssertEqual(remote.calls, 0, "the server was wiped without a confirmation")
        let accounts = await cache.loadAccounts()
        XCTAssertEqual(accounts.count, 1, "the cache was emptied without a confirmation")
    }

    @MainActor
    func testTheLocalChoiceForgetsTheCacheButKeepsTheServer() async {
        let coordinator = makeCoordinator()
        let cache = makeCache()
        let remote = WiperSpy()
        let store = makeStore(auth: makeAuth(), coordinator: coordinator, cache: cache, remote: remote)
        await seed(cache)

        store.send(.deleteDataTapped)
        destructiveButtons(of: coordinator)[0].action()
        await waitWhileDeleting(store)

        let accounts = await cache.loadAccounts()
        XCTAssertTrue(accounts.isEmpty, "the local cache still holds the records")
        XCTAssertEqual(remote.calls, 0, "the cloud copy was deleted by the local-only choice")
    }

    @MainActor
    func testTheCloudChoiceAsksAgainBeforeItDeletesAnything() async {
        let coordinator = makeCoordinator()
        let cache = makeCache()
        let remote = WiperSpy()
        let store = makeStore(auth: makeAuth(), coordinator: coordinator, cache: cache, remote: remote)
        await seed(cache)

        store.send(.deleteDataTapped)
        destructiveButtons(of: coordinator)[1].action()

        // a second, explicit confirmation: this one cannot be undone
        let alert = coordinator.navigationController.alertPath.alert as? CustomAlert
        XCTAssertEqual(alert?.buttons.filter { $0.role == .destructive }.count, 1,
                       "the second confirmation is missing")
        XCTAssertEqual(remote.calls, 0, "the server was wiped before the second confirmation")
    }

    @MainActor
    func testTheConfirmedCloudChoiceDeletesEverything() async {
        let coordinator = makeCoordinator()
        let cache = makeCache()
        let remote = WiperSpy()
        let store = makeStore(auth: makeAuth(), coordinator: coordinator, cache: cache, remote: remote)
        await seed(cache)

        store.send(.deleteDataTapped)
        destructiveButtons(of: coordinator)[1].action()
        destructiveButtons(of: coordinator)[0].action()
        await waitWhileDeleting(store)

        XCTAssertEqual(remote.calls, 1, "the server still holds the records")
        let accounts = await cache.loadAccounts()
        XCTAssertTrue(accounts.isEmpty, "the local cache still holds the records")
    }

    @MainActor
    func testWhenTheServerRefusesTheRecordsStayOnTheDevice() async {
        let coordinator = makeCoordinator()
        let cache = makeCache()
        let remote = WiperSpy()
        remote.error = URLError(.notConnectedToInternet)
        let store = makeStore(auth: makeAuth(), coordinator: coordinator, cache: cache, remote: remote)
        await seed(cache)

        store.send(.deleteDataTapped)
        destructiveButtons(of: coordinator)[1].action()
        destructiveButtons(of: coordinator)[0].action()
        await waitWhileDeleting(store)

        let accounts = await cache.loadAccounts()
        XCTAssertEqual(accounts.count, 1, "a failed wipe emptied the device anyway")
        let alert = coordinator.navigationController.alertPath.alert as? CustomAlert
        XCTAssertEqual(alert?.title, L10n.t("settings.deleteFailed"), "the failure was not reported")
    }

    @MainActor
    func testTheConfirmationIsCancellable() async {
        let coordinator = makeCoordinator()
        let cache = makeCache()
        let remote = WiperSpy()
        let store = makeStore(auth: makeAuth(), coordinator: coordinator, cache: cache, remote: remote)
        await seed(cache)

        store.send(.deleteDataTapped)
        let cancel = (coordinator.navigationController.alertPath.alert as? CustomAlert)?
            .buttons.first { $0.role == .cancel }
        XCTAssertNotNil(cancel, "there is no way out of the confirmation")
        cancel?.action()

        let accounts = await cache.loadAccounts()
        XCTAssertEqual(accounts.count, 1, "cancelling deleted the records")
        XCTAssertEqual(remote.calls, 0)
    }

    /// The destructive buttons of the alert the store just presented, in the
    /// order the user sees them.
    @MainActor
    private func destructiveButtons(of coordinator: SettingsCoordinator) -> [AlertButton] {
        let alert = coordinator.navigationController.alertPath.alert as? CustomAlert
        return alert?.buttons.filter { $0.role == .destructive } ?? []
    }

    /// The deletion runs in a `Task`; wait until the store reports it is done.
    @MainActor
    private func waitWhileDeleting(_ store: SettingsViewStore) async {
        for _ in 0..<1000 where store.state.isDeletingData {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        XCTAssertFalse(store.state.isDeletingData, "the deletion never finished")
    }

    /// One cached account, so the tests can tell an empty cache from a full one.
    @MainActor
    private func seed(_ cache: FinanceCache) async {
        await cache.save(account: FinanceAccount(
            id: "acc-1",
            familyId: "fam-1",
            name: "Cash",
            kind: .cash,
            currency: "USD",
            initialBalance: 100
        ))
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
    func makeStore(
        auth: AuthService,
        coordinator: SettingsCoordinator? = nil,
        cache: FinanceCache? = nil,
        remote: WiperSpy = WiperSpy()
    ) -> SettingsViewStore {
        let cache = cache ?? makeCache()
        return SettingsViewStore(
            coordinator: coordinator ?? makeCoordinator(),
            sync: makeSync(),
            preferences: SyncPreferences(storage: makeStorage()),
            auth: auth,
            cache: cache,
            api: makeApi(),
            purge: DataPurgeService(cache: cache, remote: remote)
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

/// Counts the server wipes, so a test can tell "asked" from "deleted".
private final class WiperSpy: FinanceRemoteWiper, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    private var _error: Error?

    var calls: Int { lock.withLock { _calls } }
    var error: Error? {
        get { lock.withLock { _error } }
        set { lock.withLock { _error = newValue } }
    }

    func deleteAllData() async throws {
        let failure = lock.withLock { () -> Error? in
            _calls += 1
            return _error
        }
        if let failure { throw failure }
    }
}

private final class InMemoryTokenStore: AuthTokenStoring {
    var token: AuthToken?
    var user: LoggedInUser?

    func clear() {
        token = nil
        user = nil
    }
}
//
//  AuthTokenStore.swift
//  AfinaNet
//
//  Persists the tokens between application launches so that the app can restore
//  its session without asking the user for the password again.
//

import Foundation
import KeyValueStorage
import Networking

public protocol AuthTokenStoring: AnyObject {
    var token: AuthToken? { get set }
    var user: LoggedInUser? { get set }
    func clear()
}

public final class DefaultAuthTokenStore: AuthTokenStoring {
    private let tokenContainer: KeyValueContainer<AuthToken>
    private let userContainer: KeyValueContainer<LoggedInUser>

    public init(
        storage: KeyValueStorageService = KeyValueStorage.default,
        prefix: String = "afina.auth."
    ) {
        tokenContainer = KeyValueContainer(storage: storage, key: prefix + "token")
        userContainer = KeyValueContainer(storage: storage, key: prefix + "user")
    }

    public var token: AuthToken? {
        get { tokenContainer.value }
        set { tokenContainer.value = newValue }
    }

    public var user: LoggedInUser? {
        get { userContainer.value }
        set { userContainer.value = newValue }
    }

    public func clear() {
        tokenContainer.value = nil
        userContainer.value = nil
    }
}

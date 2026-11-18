//
//  InMemoryAuthTokenStore.swift
//  AfinaNetTests
//
//  Keeps the session in memory so the tests do not touch `UserDefaults`.
//

import AfinaNet

final class InMemoryAuthTokenStore: AuthTokenStoring {
    var token: AuthToken?
    var user: LoggedInUser?

    func clear() {
        token = nil
        user = nil
    }
}

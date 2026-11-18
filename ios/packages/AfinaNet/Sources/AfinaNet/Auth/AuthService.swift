//
//  AuthService.swift
//  AfinaNet
//
//  Keycloak "resource owner password" grant behind the app login screen.
//  The tokens are kept in the token store so the app works autonomously
//  after the very first successful login.
//

import CommonNetworking
import Foundation
import Networking

public protocol AuthServiceProtocol: AnyObject {
    func login(login: String, password: String, completion: @escaping (Result<LoggedInUser, Error>) -> Void)
    func restore() -> LoggedInUser?
    func logout()
    var currentUser: LoggedInUser? { get }
}

public final class AuthService: AuthServiceProtocol, @unchecked Sendable {
    private let config: ApiServiceConfiguration
    private let store: AuthTokenStoring
    private let session: URLSession
    private let refreshLock = NSLock()

    /// Posted when the stored session cannot be used anymore: the refresh token
    /// was rejected or is gone, so only a new password can restore access.
    /// The tokens are cleared first, the app then asks the user to sign in again.
    public static let sessionExpiredNotification = Notification.Name("AfinaNet.AuthService.sessionExpired")

    private let notificationCenter: NotificationCenter

    public init(
        config: ApiServiceConfiguration,
        store: AuthTokenStoring = DefaultAuthTokenStore(),
        session: URLSession = .shared,
        notificationCenter: NotificationCenter = .default
    ) {
        self.config = config
        self.store = store
        self.session = session
        self.notificationCenter = notificationCenter
    }

    public var currentUser: LoggedInUser? {
        store.user
    }

    /// the bearer value for authenticated API calls
    public func tokenForRequests() -> String? {
        store.token?.accessToken
    }

    public var hasSession: Bool {
        store.token != nil
    }

    public func restore() -> LoggedInUser? {
        guard store.token != nil else { return nil }
        return store.user
    }

    public func logout() {
        store.clear()
    }

    // MARK: login

    public func login(
        login: String,
        password: String,
        completion: @escaping (Result<LoggedInUser, Error>) -> Void
    ) {
        var request = URLRequest(url: config.tokenURL)
        request.httpMethod = "POST"
        if !config.clientSecret.isEmpty {
            let credentials = "\(config.clientId):\(config.clientSecret)"
            request.setValue(
                "Basic " + Data(credentials.utf8).base64EncodedString(),
                forHTTPHeaderField: "Authorization"
            )
        }
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let clientSecret = config.clientSecret
        let clientId = config.clientId
        var items = [
            URLQueryItem(name: "grant_type", value: "password"),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "username", value: login),
            URLQueryItem(name: "password", value: password),
            URLQueryItem(name: "scope", value: "openid email")
        ]
        if !clientSecret.isEmpty {
            items.append(URLQueryItem(name: "client_secret", value: clientSecret))
        }
        request.httpBody = Self.formBody(items)

        send(request) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(payload):
                guard let payload,
                      let tokens = try? JSONDecoder().decode(TokenResponse.self, from: payload)
                else {
                    completion(.failure(AuthError.invalidCredentials))
                    return
                }
                self.store.token = tokens.asToken
                self.loadUser(completion: completion)
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    private func loadUser(completion: @escaping (Result<LoggedInUser, Error>) -> Void) {
        guard let token = store.token else {
            completion(.failure(AuthError.invalidCredentials))
            return
        }
        var request = URLRequest(url: config.userInfoURL)
        request.setValue("Bearer \(token.accessToken)", forHTTPHeaderField: "Authorization")
        send(request) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(payload):
                let user = payload
                    .flatMap { try? JSONDecoder().decode(UserInfoResponse.self, from: $0) }?
                    .asUser
                    ?? LoggedInUser(login: "user", email: nil, name: nil)
                self.store.user = user
                completion(.success(user))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    // MARK: refresh

    /// Refreshes the access token and calls back on the main queue.
    /// Several parallel calls are serialised and share the result.
    public func refresh(completion: @escaping (Error?) -> Void) {
        refreshLock.lock()
        guard let refreshToken = store.token?.refreshToken, !refreshToken.isEmpty else {
            refreshLock.unlock()
            handleExpiredSession()
            completion(AuthError.refreshFailed)
            return
        }

        var request = URLRequest(url: config.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let clientSecret = config.clientSecret
        var items = [
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "client_id", value: config.clientId),
            URLQueryItem(name: "refresh_token", value: refreshToken)
        ]
        if !clientSecret.isEmpty {
            items.append(URLQueryItem(name: "client_secret", value: clientSecret))
        }
        request.httpBody = Self.formBody(items)

        session.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }
            defer { self.refreshLock.unlock() }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard error == nil, (200 ..< 300).contains(status), let data,
                  let tokens = try? JSONDecoder().decode(TokenResponse.self, from: data)
            else {
                self.handleExpiredSession()
                DispatchQueue.main.async {
                    completion(AuthError.refreshFailed)
                }
                return
            }
            var refreshed = tokens.asToken
            if refreshed.refreshToken == nil {
                refreshed = AuthToken(
                    accessToken: refreshed.accessToken,
                    refreshToken: refreshToken,
                    tokenType: refreshed.tokenType,
                    expiresAt: refreshed.expiresAt
                )
            }
            self.store.token = refreshed
            DispatchQueue.main.async {
                completion(nil)
            }
        }
        .resume()
    }

    // MARK: session expiry

    /// Reports that the API service rejected the stored session, so the app can
    /// ask for the password. Used when a request is answered with 401/403.
    public func notifySessionExpired() {
        handleExpiredSession()
    }

    /// Drops the unusable tokens and tells the app to ask for the password again.
    /// Safe to call from any thread and more than once.
    private func handleExpiredSession() {
        guard store.token != nil else { return }
        store.clear()
        notificationCenter.post(name: Self.sessionExpiredNotification, object: self)
    }

    // MARK: helpers

    /// Encodes a form body. `URLQueryItem` with a `nil` value would serialise into a
    /// bare key (`client_secret`), which the identity provider rejects, so only
    /// fully formed items are allowed here.
    static func formBody(_ items: [URLQueryItem]) -> Data? {
        var components = URLComponents()
        components.queryItems = items
        return components.percentEncodedQuery?.data(using: .utf8)
    }

    // MARK: transport

    /// Performs a request and gives back the raw payload.
    /// `nil` payload means an empty (204) response.
    public func send(
        _ request: URLRequest,
        completion: @escaping (Result<Data?, Error>) -> Void
    ) {
        session.dataTask(with: request) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let result: Result<Data?, Error>
            if let error {
                result = .failure(AuthError.network(error.localizedDescription))
            } else if (200 ..< 300).contains(status) {
                result = .success(data)
            } else if status == 401 || status == 403 {
                let apiError = data
                    .flatMap { try? JSONDecoder().decode(KeycloakErrorResponse.self, from: $0) }
                result = .failure(
                    AuthError.network(apiError?.errorDescription ?? "Unauthorized (\(status))")
                )
            } else {
                result = .failure(AuthError.network("HTTP \(status)"))
            }
            DispatchQueue.main.async {
                completion(result)
            }
        }
        .resume()
    }
}

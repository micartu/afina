//
//  OAuthModels.swift
//  AfinaNet
//
//  Keycloak (OAuth2 password grant) token models and the token store.
//

import Foundation
import Networking

// MARK: - configuration

/// Everything needed to talk to the identity provider and the API service.
public struct ApiServiceConfiguration: Sendable {
    /// example: http://localhost:8080
    public var keycloakURL: URL
    /// example: afinapp
    public var realm: String
    /// the confidential client used by the API service
    public var clientId: String
    public var clientSecret: String
    /// example: http://localhost:5455
    public var apiBaseURL: URL

    public init(
        keycloakURL: URL,
        realm: String,
        clientId: String,
        clientSecret: String,
        apiBaseURL: URL
    ) {
        self.keycloakURL = keycloakURL
        self.realm = realm
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.apiBaseURL = apiBaseURL
    }

    public static let local = ApiServiceConfiguration(
        keycloakURL: URL(string: "http://localhost:8080")!,
        realm: "afinapp",
        clientId: "apiservice",
        clientSecret: "",
        apiBaseURL: URL(string: "http://localhost:5455")!
    )

    public var tokenURL: URL {
        keycloakURL
            .appendingPathComponent("realms")
            .appendingPathComponent(realm)
            .appendingPathComponent("protocol/openid-connect/token")
    }

    public var userInfoURL: URL {
        keycloakURL
            .appendingPathComponent("realms")
            .appendingPathComponent(realm)
            .appendingPathComponent("protocol/openid-connect/userinfo")
    }
}

// MARK: - token

public struct AuthToken: Codable, Sendable, Equatable {
    public let accessToken: String
    public let refreshToken: String?
    public let tokenType: String?
    public let expiresAt: Date?

    public init(
        accessToken: String,
        refreshToken: String?,
        tokenType: String? = "Bearer",
        expiresAt: Date?
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.tokenType = tokenType
        self.expiresAt = expiresAt
    }

    /// a token which is about to expire is refreshed a bit earlier
    public func isValid(leeway: TimeInterval = 30) -> Bool {
        guard let expiresAt else { return true }
        return expiresAt.timeIntervalSinceNow > leeway
    }
}

// MARK: - user

public struct LoggedInUser: Codable, Sendable, Equatable {
    public let login: String
    public let email: String?
    public let name: String?

    public init(login: String, email: String?, name: String?) {
        self.login = login
        self.email = email
        self.name = name
    }

    public var displayName: String {
        name ?? email ?? login
    }
}

// MARK: - errors

public enum AuthError: LocalizedError, Sendable {
    case invalidCredentials
    case unauthorized
    case network(String)
    case invalidResponse
    case missingConfiguration
    case refreshFailed

    public var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Wrong login or password."
        case .unauthorized:
            return "The session is no longer valid. Please sign in again."
        case let .network(message):
            return "Network problem: \(message)"
        case .invalidResponse:
            return "The server returned an unexpected response."
        case .missingConfiguration:
            return "The API service is not configured."
        case .refreshFailed:
            return "Could not refresh the session. Please sign in again."
        }
    }
}

// MARK: - Keycloak payloads

struct TokenResponse: Decodable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let tokenType: String?
    let expiresIn: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }

    var asToken: AuthToken {
        AuthToken(
            accessToken: accessToken,
            refreshToken: refreshToken,
            tokenType: tokenType,
            expiresAt: expiresIn.map { Date().addingTimeInterval($0) }
        )
    }
}

struct UserInfoResponse: Decodable, Sendable {
    let sub: String?
    let email: String?
    let name: String?
    let preferredUsername: String?

    enum CodingKeys: String, CodingKey {
        case sub
        case email
        case name
        case preferredUsername = "preferred_username"
    }

    var asUser: LoggedInUser {
        LoggedInUser(
            login: preferredUsername ?? email ?? sub ?? "user",
            email: email,
            name: name
        )
    }
}

struct KeycloakErrorResponse: Decodable, Sendable {
    let error: String?
    let errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
    }
}

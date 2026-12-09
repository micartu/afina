//
//  FinanceApiService.swift
//  AfinaNet
//
//  The API service client for accounts and transactions.
//  It reuses the package transports:
//   * `AuthService`          -> Keycloak tokens
//   * `AuthedNetworkService` -> adds the bearer header and retries after a refresh
//   * `DataTransferService`  -> decodes the responses
//

import CommonNetworking
import Foundation
import Networking

// MARK: - API enums

/// `AfinApp.Data.Entities.AccountType`: Checking, Savings, Cash, CreditCard, Investment.
/// `System.Text.Json` writes the enum as its ordinal, so the numbers are part of the
/// API contract and must match the server declaration order.
public enum ApiAccountType: Int, Codable, Sendable, CaseIterable {
    case checking = 0
    case savings = 1
    case cash = 2
    case creditCard = 3
    case investment = 4

    /// name used by `AccountKind` in the cache layer
    public var kindName: String {
        switch self {
        case .checking: return "Checking"
        case .savings: return "Savings"
        case .cash: return "Cash"
        case .creditCard: return "CreditCard"
        case .investment: return "Investment"
        }
    }

    public init?(kindName: String) {
        guard let match = Self.allCases.first(where: { $0.kindName == kindName }) else { return nil }
        self = match
    }
}

/// `AfinApp.Data.Entities.TransactionType`: Income, Expense, Transfer.
public enum ApiTransactionType: Int, Codable, Sendable, CaseIterable {
    case income = 0
    case expense = 1
    case transfer = 2

    /// name used by `TransactionKind` in the cache layer
    public var kindName: String {
        switch self {
        case .income: return "Income"
        case .expense: return "Expense"
        case .transfer: return "Transfer"
        }
    }

    public init?(kindName: String) {
        guard let match = Self.allCases.first(where: { $0.kindName == kindName }) else { return nil }
        self = match
    }
}

// MARK: - DTOs

public struct AccountDto: Codable, Sendable, Equatable {
    public let id: String
    public let familyId: String
    public let name: String
    /// the API sends the account kind as the numeric value of its enum
    public let type: ApiAccountType
    public let currency: String
    public let initialBalance: Double
    /// maximum the issuer granted; only a credit card carries one
    public let creditLimit: Double?

    public init(
        id: String,
        familyId: String,
        name: String,
        type: ApiAccountType,
        currency: String,
        initialBalance: Double,
        creditLimit: Double? = nil
    ) {
        self.id = id
        self.familyId = familyId
        self.name = name
        self.type = type
        self.currency = currency
        self.initialBalance = initialBalance
        self.creditLimit = creditLimit
    }

    /// `CreateAccountRequest` / `UpdateAccountRequest` on the API service side.
    ///
    /// `familyId` is left out: the API service puts the account into the household of the
    /// signed-in caller and ignores what the client sends, so sending it could only ever be
    /// wrong — an empty id is rejected outright as an invalid GUID.
    struct Payload: Encodable {
        let name: String
        let type: ApiAccountType
        let currency: String
        let initialBalance: Double
        let creditLimit: Double?
    }

    func asRequestPayload() -> Payload {
        Payload(
            name: name,
            type: type,
            currency: currency,
            initialBalance: initialBalance,
            // the API service ignores the limit of every kind but a credit card,
            // so it is only sent where it means something
            creditLimit: type == .creditCard ? creditLimit : nil
        )
    }
}

/// A family member a transaction can be attributed to (`api/users`).
public struct UserDto: Codable, Sendable, Equatable {
    public let id: String
    public let familyId: String
    public let email: String
    public let displayName: String

    public init(id: String, familyId: String, email: String, displayName: String) {
        self.id = id
        self.familyId = familyId
        self.email = email
        self.displayName = displayName
    }

    /// `CreateUserRequest` on the API service side
    struct CreatePayload: Encodable {
        let displayName: String
        let email: String?
    }

    func asCreatePayload() -> CreatePayload {
        CreatePayload(displayName: displayName, email: email.isEmpty ? nil : email)
    }
}

/// A spending / income category of the API service (`api/categories`).
public struct CategoryDto: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    /// the API sends the transaction type of the category as its ordinal
    public let type: ApiTransactionType
    public let hexColor: String

    public init(
        id: String,
        name: String,
        type: ApiTransactionType,
        hexColor: String
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.hexColor = hexColor
    }

    /// `CreateCategoryRequest` on the API service side; the id of a new
    /// category is generated by the service
    struct CreatePayload: Encodable {
        let name: String
        let type: ApiTransactionType
        let hexColor: String
    }

    func asCreatePayload() -> CreatePayload {
        CreatePayload(name: name, type: type, hexColor: hexColor)
    }
}

public struct TransactionDto: Codable, Sendable, Equatable {
    public let id: String
    public let accountId: String
    public let categoryId: String?
    public let actorUserId: String?
    public let amount: Double
    public let date: Date
    public let description: String
    /// the API sends the transaction kind as the numeric value of its enum
    public let type: ApiTransactionType
    public let targetAccountId: String?

    public init(
        id: String,
        accountId: String,
        categoryId: String?,
        actorUserId: String?,
        amount: Double,
        date: Date,
        description: String,
        type: ApiTransactionType,
        targetAccountId: String?
    ) {
        self.id = id
        self.accountId = accountId
        self.categoryId = categoryId
        self.actorUserId = actorUserId
        self.amount = amount
        self.date = date
        self.description = description
        self.type = type
        self.targetAccountId = targetAccountId
    }

    /// the payload the API service expects for create/update.
    /// - Parameter includeId: set for a create: the device generates the id so the
    ///   record keeps its identity once the API service stores it.
    func asRequestPayload(includeId: Bool = false) -> Payload {
        Payload(
            id: includeId ? id : nil,
            accountId: accountId,
            categoryId: categoryId,
            actorUserId: actorUserId,
            amount: amount,
            date: date,
            description: description,
            type: type,
            targetAccountId: targetAccountId
        )
    }

    struct Payload: Encodable {
        /// omitted when nil, so an update body carries no id
        let id: String?
        let accountId: String
        let categoryId: String?
        let actorUserId: String?
        let amount: Double
        let date: Date
        let description: String
        let type: ApiTransactionType
        let targetAccountId: String?
    }
}

// MARK: - protocol

public protocol FinanceApiServiceProtocol: AnyObject {
    func getAccounts(completion: @escaping (Result<[AccountDto], Error>) -> Void)
    func createAccount(_ dto: AccountDto, completion: @escaping (Result<AccountDto, Error>) -> Void)
    func updateAccount(_ dto: AccountDto, completion: @escaping (Result<AccountDto, Error>) -> Void)
    func getTransactions(completion: @escaping (Result<[TransactionDto], Error>) -> Void)
    func createTransaction(_ dto: TransactionDto, completion: @escaping (Result<TransactionDto, Error>) -> Void)
    func updateTransaction(_ dto: TransactionDto, completion: @escaping (Result<TransactionDto, Error>) -> Void)
    func deleteTransaction(id: String, completion: @escaping (Result<Void, Error>) -> Void)

    func getUsers(completion: @escaping (Result<[UserDto], Error>) -> Void)
    func createUser(_ dto: UserDto, completion: @escaping (Result<UserDto, Error>) -> Void)

    func getCategories(completion: @escaping (Result<[CategoryDto], Error>) -> Void)
    func createCategory(_ dto: CategoryDto, completion: @escaping (Result<CategoryDto, Error>) -> Void)

    /// Wipes every record the signed-in user owns on the API service (`DELETE api/data`).
    func deleteAllData(completion: @escaping (Result<Void, Error>) -> Void)
}

// MARK: - implementation

public final class FinanceApiService: FinanceApiServiceProtocol, @unchecked Sendable {
    private let transfer: DataTransferService
    private let decoder = ApiJSONResponseDecoder()
    private let auth: AuthService

    /// - Parameter sessionManager: the transport used for the requests.
    ///   Tests pass a stub so the service can be verified without the API service running.
    public init(
        config: ApiServiceConfiguration,
        auth: AuthService,
        sessionManager: NetworkSessionManager = DefaultNetworkSessionManager()
    ) {
        let networkConfig = ApiDataNetworkConfig(
            baseURL: { config.apiBaseURL },
            verbose: false
        )
        let networkService = DefaultNetworkService(
            config: networkConfig,
            sessionManager: sessionManager
        )
        let authed = AuthedNetworkService(
            networkService: networkService,
            auth: TokenRefreshBridge(auth: auth),
            bearerAdder: { [weak auth] request in
                guard let token = auth?.tokenForRequests() else { return request }
                var request = request
                request.setValue(Defaults.bearer + token, forHTTPHeaderField: Defaults.authorization)
                return request
            }
        )
        transfer = DefaultDataTransferService(with: authed)
        self.auth = auth
    }

    public func getAccounts(completion: @escaping (Result<[AccountDto], Error>) -> Void) {
        transfer.request(
            with: Endpoint<[AccountDto]>(
                path: "api/accounts",
                method: .get,
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func createAccount(
        _ dto: AccountDto,
        completion: @escaping (Result<AccountDto, Error>) -> Void
    ) {
        transfer.request(
            with: Endpoint<AccountDto>(
                path: "api/accounts",
                method: .post,
                bodyParametersEncodable: dto.asRequestPayload(),
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func updateAccount(
        _ dto: AccountDto,
        completion: @escaping (Result<AccountDto, Error>) -> Void
    ) {
        transfer.request(
            with: Endpoint<AccountDto>(
                path: "api/accounts/\(dto.id)",
                method: .put,
                bodyParametersEncodable: dto.asRequestPayload(),
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    /// The categories the transactions are grouped by (`api/categories`).
    public func getCategories(completion: @escaping (Result<[CategoryDto], Error>) -> Void) {
        transfer.request(
            with: Endpoint<[CategoryDto]>(
                path: "api/categories",
                method: .get,
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func createCategory(
        _ dto: CategoryDto,
        completion: @escaping (Result<CategoryDto, Error>) -> Void
    ) {
        transfer.request(
            with: Endpoint<CategoryDto>(
                path: "api/categories",
                method: .post,
                bodyParametersEncodable: dto.asCreatePayload(),
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func getTransactions(completion: @escaping (Result<[TransactionDto], Error>) -> Void) {
        transfer.request(
            with: Endpoint<[TransactionDto]>(
                path: "api/transactions",
                method: .get,
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func getUsers(completion: @escaping (Result<[UserDto], Error>) -> Void) {
        transfer.request(
            with: Endpoint<[UserDto]>(
                path: "api/users",
                method: .get,
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    /// Adds a family member who does not sign in, so a transaction can still be attributed.
    public func createUser(
        _ dto: UserDto,
        completion: @escaping (Result<UserDto, Error>) -> Void
    ) {
        transfer.request(
            with: Endpoint<UserDto>(
                path: "api/users",
                method: .post,
                bodyParametersEncodable: dto.asCreatePayload(),
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func createTransaction(
        _ dto: TransactionDto,
        completion: @escaping (Result<TransactionDto, Error>) -> Void
    ) {
        transfer.request(
            with: Endpoint<TransactionDto>(
                path: "api/transactions",
                method: .post,
                bodyParametersEncodable: dto.asRequestPayload(includeId: true),
                responseDecoder: decoder
            )
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func updateTransaction(
        _ dto: TransactionDto,
        completion: @escaping (Result<TransactionDto, Error>) -> Void
    ) {
        transfer.request(
            with: Endpoint<TransactionDto>(
                path: "api/transactions/\(dto.id)",
                method: .put,
                bodyParametersEncodable: dto.asRequestPayload(),
                responseDecoder: decoder
            )
        ) { result in
            if case let .failure(error) = result, Self.isNotFound(error) {
                // the record the caller wanted to update does not exist on the
                // server, so storing it is what the caller meant to achieve
                self.createTransaction(dto, completion: completion)
                return
            }
            completion(self.unwrap(result))
        }
    }

    /// The "delete everything I have" call of the settings tab: the API service removes every
    /// record the caller owns, so the local cache has to be cleared as well.
    public func deleteAllData(completion: @escaping (Result<Void, Error>) -> Void) {
        transfer.request(
            with: Endpoint<Void>(path: "api/data", method: .delete)
        ) { result in
            completion(self.unwrap(result))
        }
    }

    public func deleteTransaction(id: String, completion: @escaping (Result<Void, Error>) -> Void) {
        transfer.request(
            with: Endpoint<Void>(path: "api/transactions/\(id)", method: .delete)
        ) { result in
            if case let .failure(error) = result, Self.isNotFound(error) {
                // the record is already gone on the server: the end state is the one
                // the caller asked for, so this is not a sync failure
                completion(.success(()))
                return
            }
            completion(self.unwrap(result))
        }
    }

    private static func isNotFound(_ error: DataTransferError) -> Bool {
        switch error {
        case let .networkFailure(inner):
            return inner.hasStatusCode(404)
        case let .resolvedNetworkFailure(inner):
            return (inner as? NetworkError)?.hasStatusCode(404) ?? false
        default:
            return false
        }
    }

    private func unwrap<T>(_ result: Result<T, DataTransferError>) -> Result<T, Error> {
        result.mapError { classify($0) }
    }

    private func unwrap(_ result: Result<Void, DataTransferError>) -> Result<Void, Error> {
        result.mapError { classify($0) }
    }

    /// The transport wraps every rejected response into `.networkFailure`, so the
    /// status code has to be inspected here: callers get a plain `AuthError` when
    /// the session is no longer accepted and the raw transport error otherwise.
    private func classify(_ error: DataTransferError) -> Error {
        let networkError: NetworkError?
        switch error {
        case let .networkFailure(inner):
            networkError = inner
        case let .resolvedNetworkFailure(inner):
            networkError = inner as? NetworkError
        default:
            networkError = nil
        }
        guard let networkError,
              networkError.hasStatusCode(401) || networkError.hasStatusCode(403)
        else {
            return error
        }
        // the stored session is not accepted anymore: the app has to ask for the password
        auth.notifySessionExpired()
        return AuthError.unauthorized
    }
}

// MARK: - adapters

/// lets `AuthedNetworkService` refresh the Keycloak token
final class TokenRefreshBridge: TokenRefreshHandlerProtocol {
    private weak var auth: AuthService?

    init(auth: AuthService) {
        self.auth = auth
    }

    func refreshToken(completion: @escaping ((Error?) -> Void)) {
        auth?.refresh(completion: completion)
    }
}


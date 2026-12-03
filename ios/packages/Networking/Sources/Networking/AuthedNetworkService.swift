//
//  AuthedNetworkService.swift
//
//
//  Created by Michael Artuerhof on 15.08.2024.
//

import Foundation
import CommonFun

open class AuthedNetworkService {
    let networkService: NetworkService
    let auth: TokenRefreshHandlerProtocol
    var bearerAdder: ((URLRequest) -> URLRequest?)?
    let clearTokens: (() -> Void)?
    var issuingErrors: Int = 0
    var lastRefreshTime: Date?

    public init(
        networkService: NetworkService,
        auth: TokenRefreshHandlerProtocol,
        bearerAdder: ((URLRequest) -> URLRequest?)?,
        clearTokens: (() -> Void)? = nil
    ) {
        self.networkService = networkService
        self.auth = auth
        self.bearerAdder = bearerAdder
        self.clearTokens = clearTokens
    }

    enum const {
        static let timeout: TimeInterval = 1
        static let maxErrs = 3
    }
}

// MARK: - NetworkService

extension AuthedNetworkService: NetworkService {
    public func request(
        endpoint: Requestable,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable? {
        performRequest(endpoint: endpoint, retries: 0, completion: completion)
    }

    private func performRequest(
        endpoint: Requestable,
        retries: Int,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable? {
        let ept: Requestable
        if let bearerAdder {
            var endpoint = endpoint
            endpoint.interceptChain.insert(bearerAdder, at: 0)
            ept = endpoint
        } else {
            ept = endpoint
        }
        return networkService.request(endpoint: ept) { [weak self] res in
            switch res {
            case let .success(data):
                DispatchQueue.main.async { completion(.success(data)) }
            case let .failure(err):
                self?.handleError(
                    err,
                    retries: retries,
                    maxRetries: endpoint.maxRefreshRetries,
                    retryBlock: {
                        // ignore cancellable
                        _ = self?.performRequest(endpoint: endpoint, retries: retries + 1, completion: completion)
                    },
                    failureBlock: { _ in
                        DispatchQueue.main.async {
                            completion(.failure(err))
                        }
                    }
                )
            }
        }
    }
}

// MARK: - private

extension AuthedNetworkService {
    private func needToRecreateOn(_ error: NetworkError) -> Bool {
        let reissuingCodes = [400, 403]
        let need2recreate = reissuingCodes
            .map { error.hasStatusCode($0) }
        if need2recreate.contains(true),
           let clearTokens {
            // recreate the token
            clearTokens()
            issuingErrors += 1
            return true
        }
        return false
    }

    /// Whether a request that already retried `retries` times may refresh or
    /// recreate its token once more. A `nil` limit keeps the previous
    /// (unbounded) behaviour.
    private func withinRefreshLimit(retries: Int, maxRetries: Int?) -> Bool {
        guard let maxRetries else { return true }
        return retries < maxRetries
    }

    func decideOnError(
        _ error: Error,
        retries: Int,
        maxRetries: Int?,
        retryBlock: @escaping (() -> Void),
        failureBlock: @escaping ((Error?) -> Void)
    ) {
        if issuingErrors < const.maxErrs,
           withinRefreshLimit(retries: retries, maxRetries: maxRetries),
           let error = error as? DataTransferError {
            switch error {
            case let .networkFailure(netErr):
                if needToRecreateOn(netErr) {
                    retryBlock()
                } else {
                    failureBlock(error)
                }
            default:
                failureBlock(error)
            }
        } else {
            failureBlock(error)
        }
    }

    private func tryRefreshTokenFor(
        _ error: Error,
        retries: Int,
        maxRetries: Int?,
        retryBlock: @escaping (() -> Void),
        failureBlock: @escaping ((Error?) -> Void)
    ) {
        var handled = false
        let now = Date()
        if let lastRefreshTime, now.timeIntervalSince(lastRefreshTime) < const.timeout {
            // something strage happens
            // refreshing queries are too frequent:
            if issuingErrors < const.maxErrs {
                issuingErrors += 1
                self.lastRefreshTime = now
                handled = true
            }
        } else {
            lastRefreshTime = now
            handled = true
        }
        if handled {
            // ignore qrator warnings
            guard !error.isQrator else {
                failureBlock(DataTransferError.qRator)
                return
            }
            auth.refreshToken { [weak self] err in
                if let err {
                    self?.decideOnError(
                        err,
                        retries: retries,
                        maxRetries: maxRetries,
                        retryBlock: retryBlock,
                        failureBlock: failureBlock
                    )
                } else {
                    retryBlock()
                }
            }
        } else {
            // cannot refresh token, the error reappears
            clearTokens?()
            lastRefreshTime = nil
            issuingErrors = 0
            failureBlock(error)
        }
    }

    func handleError(
        _ error: Error,
        retries: Int,
        maxRetries: Int?,
        retryBlock: @escaping (() -> Void),
        failureBlock: @escaping ((Error?) -> Void)
    ) {
        var handled = false
        let refreshables = [401]
        let mayRetry = withinRefreshLimit(retries: retries, maxRetries: maxRetries)
        func tryRefreshToken() {
            // Do not refresh forever when the request itself caps its retries.
            guard mayRetry else { return }
            handled = true
            tryRefreshTokenFor(
                error,
                retries: retries,
                maxRetries: maxRetries,
                retryBlock: retryBlock,
                failureBlock: failureBlock
            )
        }
        if let err = error as? NetworkError {
            let need2update = refreshables
                .map { err.hasStatusCode($0) }
            if need2update.contains(true) {
                tryRefreshToken()
            } else if case .auth = err {
                tryRefreshToken()
            } else if mayRetry, needToRecreateOn(err), issuingErrors < const.maxErrs {
                handled = true
                retryBlock()
            }
        } else if let error = error as? DataTransferError {
            if case let .networkFailure(networkError) = error {
                if case let .error(statusCode, _, _) = networkError {
                    if refreshables.contains(statusCode) {
                        tryRefreshToken()
                    }
                }
            }
        }
        if !handled {
            failureBlock(error)
        }
    }
}

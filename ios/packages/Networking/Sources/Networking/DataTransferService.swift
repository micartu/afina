//
//  DataTransferService.swift
//  App
//
//  Created by Oleh Kudinov on 01.10.18.
//

import CommonNetworking
import Foundation

public protocol DataTransferService {
    typealias CompletionHandler<T> = (Result<T, DataTransferError>) -> Void

    @discardableResult
    func request<T: Decodable, E: ResponseRequestable>(
        with endpoint: E,
        file: String,
        completion: @escaping CompletionHandler<T>
    ) -> NetworkCancellable? where E.Response == T

    @discardableResult
    func request<E: ResponseRequestable>(
        with endpoint: E,
        file: String,
        completion: @escaping CompletionHandler<Void>
    ) -> NetworkCancellable? where E.Response == Void
}

public extension DataTransferService {
    @discardableResult
    func request<T: Decodable, E: ResponseRequestable>(
        with endpoint: E,
        autofile: String = #file,
        line: Int = #line,
        completion: @escaping CompletionHandler<T>
    ) -> NetworkCancellable? where E.Response == T {
        request(
            with: endpoint,
            file: autofile+":\(line)",
            completion: completion
        )
    }

    @discardableResult
    func request<E: ResponseRequestable>(
        with endpoint: E,
        autofile: String = #file,
        line: Int = #line,
        completion: @escaping CompletionHandler<Void>
    ) -> NetworkCancellable? where E.Response == Void {
        request(
            with: endpoint,
            file: autofile+":\(line)",
            completion: completion
        )
    }
}

public protocol DataTransferErrorResolver {
    func resolve(error: NetworkError) -> Error
}

public protocol ResponseDecoder {
    func decode<T: Decodable>(_ data: Data) throws -> T
}

public protocol DefaultTransferDecodingProtocol {
    var errorLogger: DataTransferErrorLogger { get }
}

public extension DefaultTransferDecodingProtocol {}

public protocol DataTransferErrorLogger {
    func log(error: Error, dict: [String: Any]?)
}

public extension DataTransferErrorLogger {
    func log(error: Error) {
        log(error: error, dict: nil)
    }
}

open class BaseDataTransferService {
    public let errorResolver: DataTransferErrorResolver
    public let errorLogger: DataTransferErrorLogger

    public init(
        errorResolver: DataTransferErrorResolver = DefaultDataTransferErrorResolver(),
        errorLogger: DataTransferErrorLogger = DefaultDataTransferErrorLogger()
    ) {
        self.errorResolver = errorResolver
        self.errorLogger = errorLogger
    }
}

public extension BaseDataTransferService {
    func decode<T: Decodable>(data: Data?, decoder: ResponseDecoder) -> Result<T, DataTransferError> {
        do {
            guard let data = data else { return .failure(.noResponse) }
            if let empty = EmptyResponse() as? T {
                return .success(empty)
            }
            let result: T = try decoder.decode(data)
            return .success(result)
        } catch {
            if let data {
                errorLogger.log(
                    error: error,
                    dict: [
                        "data": String(data: data, encoding: .utf8) ?? "?"
                    ]
                )
            } else {
                errorLogger.log(error: error)
            }
            return .failure(.parsing(error))
        }
    }

    func resolve(networkError error: NetworkError) -> DataTransferError {
        let resolvedError = errorResolver.resolve(error: error)
        return resolvedError is NetworkError ?
            .networkFailure(error) :
            .resolvedNetworkFailure(resolvedError)
    }
}

public final class DefaultDataTransferService: BaseDataTransferService {
    let networkService: NetworkService
    let errorRecover: NetworkErrorRecoverable?

    public init(
        with networkService: NetworkService,
        errorResolver: DataTransferErrorResolver = DefaultDataTransferErrorResolver(),
        errorRecover: NetworkErrorRecoverable? = nil,
        errorLogger: DataTransferErrorLogger = DefaultDataTransferErrorLogger()
    ) {
        self.networkService = networkService
        self.errorRecover = errorRecover
        super.init(
            errorResolver: errorResolver,
            errorLogger: errorLogger
        )
    }
}

extension DefaultDataTransferService: DataTransferService {
    private func describe<E: ResponseRequestable>(_ endpoint: E, file: String) -> [String: Any] {
        [
            "file": file,
            "path": endpoint.path,
            "method": endpoint.method.rawValue,
            "queryParameters": endpoint.queryParameters,
            "headerParameters": endpoint.headerParameters,
            "bodyParameters": endpoint.bodyParameters,
            "bodyEncoding": endpoint.bodyEncoding
        ]
    }

    public func request<T: Decodable, E: ResponseRequestable>(
        with endpoint: E,
        file: String,
        completion: @escaping CompletionHandler<T>
    ) -> NetworkCancellable? where E.Response == T {
        var isCompleted = false
        let lock = NSLock()
        let networkRequest = networkService.request(endpoint: endpoint) { [weak self] result in
            lock.lock()
            isCompleted = true
            lock.unlock()
            switch result {
            case let .success(data):
                self?.parse(
                    data: data,
                    on: endpoint,
                    file: file,
                    retryCallback: { [weak self] in
                        _ = self?.request(with: endpoint, completion: completion)
                    },
                    completion: completion
                )
            case let .failure(error):
                self?.errorLogger.log(error: error, dict: self?.describe(endpoint, file: file))
                if let error = self?.resolve(networkError: error) {
                    DispatchQueue.main.async {
                        completion(.failure(error))
                    }
                }
            }
        }

        if let timeout = endpoint.timeoutInterval {
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                lock.lock()
                let shouldCancel = !isCompleted
                lock.unlock()
                if shouldCancel {
                    networkRequest?.cancel()
                    DispatchQueue.main.async {
                        completion(.failure(.networkFailure(.timeout)))
                    }
                }
            }
        }

        return networkRequest
    }

    public func request<E>(
        with endpoint: E,
        file: String,
        completion: @escaping CompletionHandler<Void>
    ) -> NetworkCancellable? where E: ResponseRequestable, E.Response == Void {
        networkService.request(endpoint: endpoint) { [weak self] result in
            switch result {
            case .success:
                DispatchQueue.main.async { completion(.success(())) }
            case let .failure(error):
                self?.errorLogger.log(error: error, dict: self?.describe(endpoint, file: file))
                if let error = self?.resolve(networkError: error) {
                    DispatchQueue.main.async {
                        completion(.failure(error))
                    }
                }
            }
        }
    }
}

// MARK: - DefaultDataTransferService - private

private extension DefaultDataTransferService {
    func parse<T: Decodable, E: ResponseRequestable>(
        data: Data?,
        on endpoint: E,
        file: String,
        retryCallback: @escaping () -> Void,
        completion: @escaping CompletionHandler<T>
    ) {
        let result: Result<T, DataTransferError> = decode(data: data, decoder: endpoint.responseDecoder)
        let ret = {
            DispatchQueue.main.async {
                completion(result)
            }
        }
        switch result {
        case .success:
            ret()
        case let .failure(error):
            if let recovery = errorRecover {
                recovery.recover(error: error, data: data) { [weak self] err in
                    if let err {
                        self?.errorLogger.log(error: err, dict: self?.describe(endpoint, file: file))
                        ret()
                    } else {
                        retryCallback()
                    }
                }
            } else {
                ret()
            }
        }
    }
}

// MARK: - Logger

public final class DefaultDataTransferErrorLogger: DataTransferErrorLogger {
    public init() {}

    public func log(error: Error, dict: [String: Any]?) {
        printIfDebug("-------------")
        printIfDebug("\(error)")
        #if DEBUG
        if let dict = dict {
            printIfDebug("additionalInfo: \(dict)")
        }
        #endif
    }
}

// MARK: - Error Resolver

public class DefaultDataTransferErrorResolver: DataTransferErrorResolver {
    public init() {}
    public func resolve(error: NetworkError) -> Error {
        return error
    }
}

// MARK: - Response Decoders

public class JSONResponseDecoder: ResponseDecoder {
    private let jsonDecoder = JSONDecoder()
    public init() {}
    public func decode<T: Decodable>(_ data: Data) throws -> T {
        return try jsonDecoder.decode(T.self, from: data)
    }
}

public class RawDataResponseDecoder: ResponseDecoder {
    public init() {}

    enum CodingKeys: String, CodingKey {
        case `default` = ""
    }

    public func decode<T: Decodable>(_ data: Data) throws -> T {
        if T.self is Data.Type, let data = data as? T {
            return data
        } else {
            let context = DecodingError.Context(
                codingPath: [CodingKeys.default],
                debugDescription: "Expected Data type"
            )
            throw Swift.DecodingError.typeMismatch(T.self, context)
        }
    }
}

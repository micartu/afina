//
//  CachableDataTransferService.swift
//  Networking
//
//  Created by Michael Artuerhof on 26.08.2025.
//

public protocol CachableDataTransferService {
    typealias CompletionHandler<T> = (Result<T, DataTransferError>) -> Void

    var networkTransport: DataTransferService { get }

    @discardableResult
    func request<T: Codable, E: ResponseRequestable>(
        with endpoint: E,
        file: String,
        completion: @escaping CompletionHandler<T>
    ) -> NetworkCancellable? where E.Response == T

    func clearCache()
    func clearCache(file: String, completion: (() -> Void)?)

    func clearCache<E: ResponseRequestable>(
        with endpoint: E,
        file: String,
        completion: (() -> Void)?
    )

    func clearCache(file: String)
}

public extension CachableDataTransferService {
    @discardableResult
    func request<T: Codable, E: ResponseRequestable>(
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

    func clearCache<E: ResponseRequestable>(
        with endpoint: E,
        autofile: String = #file,
        line: Int = #line,
        completion: (() -> Void)?
    ) {
        clearCache(
            with: endpoint,
            file: autofile+":\(line)",
            completion: completion
        )
    }

    func clearCache(file: String) {
        clearCache(file: file, completion: nil)
    }
}

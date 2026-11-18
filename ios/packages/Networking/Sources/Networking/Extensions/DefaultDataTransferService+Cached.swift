//
//  DefaultDataTransferService+Cached.swift
//  Networking
//
//  Created by Michael Artuerhof on 26.08.2025.
//

extension DefaultDataTransferService: CachableDataTransferService {
    public func clearCache(file: String, completion: (() -> Void)?) { completion?() }

    public func clearCache<E: ResponseRequestable>(
        with endpoint: E,
        file: String,
        completion: (() -> Void)?
    ) {
        completion?()
    }

    public func clearCache() {}

    public var networkTransport: any DataTransferService {
        self
    }
}

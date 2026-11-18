//
//  NetworkCommonFun.swift
//
//
//  Created by Michael Artuerhof on 01.12.2022.
//

import Foundation
@testable import Networking
@testable import NetworkingTestMocks

public func networkService(
    data: Data?,
    error: Error?,
    responseDelay: TimeInterval = 0,
    response: HTTPURLResponse? = nil,
    hook: ((URLRequest) -> Void)? = nil
) -> NetworkService {
    let config = NetworkConfigurableMock(
        baseURL: URL(fileURLWithPath: "")
    )
    let manager = NetworkSessionManagerMock(
        response: response,
        responseDelay: responseDelay,
        data: data,
        error: error
    )
    manager.hook = hook
    return DefaultNetworkService(
        config: config,
        sessionManager: manager
    )
}

public class NoCachingTransport: CachableDataTransferService {
    public let networkTransport: DataTransferService

    public init(networkTransport: DataTransferService) {
        self.networkTransport = networkTransport
    }

    public func clearCache(file: String, completion: (() -> Void)?) { completion?() }

    public func request<T, E>(
        with endpoint: E,
        file: String,
        completion: @escaping CompletionHandler<T>
    ) -> (any NetworkCancellable)? where T: Decodable,
                                         T: Encodable,
                                         T == E.Response,
                                         E: ResponseRequestable {
        networkTransport.request(with: endpoint, file: file, completion: completion)
    }

    public func clearCache() {}

    public func clearCache<E>(
        with endpoint: E,
        file: String,
        completion: (() -> Void)?
    ) where E: Networking.ResponseRequestable {
        completion?()
    }
}

public func defDataTransferFrom(
    _ net: NetworkService
) -> DataTransferService {
    DefaultDataTransferService(with: net)
}

public func defNoCachingDataTransferFrom(
    _ net: NetworkService
) -> CachableDataTransferService {
    NoCachingTransport(
        networkTransport: defDataTransferFrom(net)
    )
}

public func network(
    data: Data?,
    error: Error?,
    response: HTTPURLResponse? = nil,
    responseDelay: TimeInterval = 0,
    hook: ((URLRequest) -> Void)? = nil
) -> DataTransferService {
    let net = networkService(
        data: data,
        error: error,
        responseDelay: responseDelay,
        response: response,
        hook: hook
    )
    return defDataTransferFrom(net)
}

public func responseWith(
    code: Int,
    headerFields: [String: String]? = nil
) -> HTTPURLResponse? {
    HTTPURLResponse(
        url: URL(fileURLWithPath: "."),
        statusCode: code,
        httpVersion: nil,
        headerFields: headerFields
    )
}

private func buildJSonFrom<T: Encodable>(_ data: T?) -> Data? {
    let json: Data?
    if let data = data {
        let encoder = JSONEncoder()
        json = try? encoder.encode(data)
    } else {
        json = nil
    }
    return json
}

public func buildNetworkFor<T: Encodable>(
    _ data: T?,
    error: Error?,
    responseDelay: TimeInterval = 0,
    response: HTTPURLResponse? = nil,
    hook: ((URLRequest) -> Void)? = nil
) -> DataTransferService {
    let json = buildJSonFrom(data)
    return network(
        data: json,
        error: error,
        response: response,
        responseDelay: responseDelay,
        hook: hook
    )
}

public func getSessionManagerFor(_ net: NetworkService) -> NetworkSessionManagerMock? {
    if let srv = net as? DefaultNetworkService,
       let manager = srv.sessionManager as? NetworkSessionManagerMock {
        return manager
    }
    return nil
}

public func getManagerFor(_ net: DataTransferService) -> NetworkSessionManagerMock? {
    if let nettr = net as? DefaultDataTransferService {
        return getSessionManagerFor(nettr.networkService)
    }
    return nil
}

public func changeAnswerInNetworkFor<T: Encodable>(
    _ net: DataTransferService,
    response: HTTPURLResponse? = nil,
    data: T?,
    error: Error?
) {
    let json = buildJSonFrom(data)
    changeAnswerJSONInNetworkFor(
        net,
        response: response,
        data: json,
        error: error
    )
}

public func changeAnswerJSONInNetworkFor(
    _ net: DataTransferService,
    response: HTTPURLResponse? = nil,
    data: Data?,
    error: Error?
) {
    if let manager = getManagerFor(net) {
        manager.data = data
        manager.response = response
        manager.error = error
    }
}

public func changeErrorInNetworkFor(
    _ net: DataTransferService,
    response: HTTPURLResponse? = nil,
    error: Error?
) {
    if let manager = getManagerFor(net) {
        manager.response = response
        manager.data = nil
        manager.error = error
    }
}

public func changeAnswerInNetFor<T: Encodable>(
    _ net: NetworkService,
    response: HTTPURLResponse? = nil,
    data: T?,
    error: Error?
) {
    if let manager = getSessionManagerFor(net) {
        let json = buildJSonFrom(data)
        manager.data = json
        manager.response = response
        manager.error = error
    }
}

public func changeNetworkHookFor(
    _ net: DataTransferService,
    hook: ((URLRequest) -> Void)?
) {
    if let manager = getManagerFor(net) {
        manager.hook = hook
    }
}

public func changeNetworkPreDataHookFor(
    _ net: DataTransferService,
    hook: ((URLRequest) -> Void)?
) {
    if let manager = getManagerFor(net) {
        manager.hookBeforeReturningData = hook
    }
}

//
//  NetworkSessionManagerMock.swift
//  AppTests
//
//  Created by Oleh Kudinov on 16.08.19.
//

import CommonNetworking
import Foundation

extension URLSessionTask: NetworkCancellable {}

public final class NetworkSessionManagerMock: NetworkSessionManager {
    public var response: HTTPURLResponse?
    public var data: Data?
    public var error: Error?
    public var receivedProgressHandler: ProgressHandler?
    public let responseDelay: TimeInterval
    public var hookBeforeReturningData: ((URLRequest) -> Void)?
    public var hook: ((URLRequest) -> Void)?

    public init(
        response: HTTPURLResponse?,
        responseDelay: TimeInterval = 0,
        data: Data?,
        error: Error?
    ) {
        self.response = response
        self.responseDelay = responseDelay
        self.data = data
        self.error = error
    }

    public func request(
        _ request: URLRequest,
        progress: ProgressHandler?,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable {
        self.receivedProgressHandler = progress
        hookBeforeReturningData?(request)
        if responseDelay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + responseDelay) {
                completion(self.data, self.response, self.error)
            }
        } else {
            completion(data, response, error)
        }
        hook?(request)
        progress?(1)
        return URLSessionDataTask()
    }
}

//
//  NetworkSessionManager.swift
//
//
//  Created by Michael Artuerhof on 27.10.2021.
//

import Foundation

public protocol NetworkSessionManager {
    typealias CompletionHandler = (Data?, URLResponse?, Error?) -> Void

    /// Reports how much of the request body has been sent, as a fraction from
    /// `0` to `1`.
    typealias ProgressHandler = (Double) -> Void

    func request(
        _ request: URLRequest,
        progress: ProgressHandler?,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable
}

public extension NetworkSessionManager {
    /// Convenience for requests that do not observe upload progress.
    func request(
        _ request: URLRequest,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable {
        self.request(request, progress: nil, completion: completion)
    }
}

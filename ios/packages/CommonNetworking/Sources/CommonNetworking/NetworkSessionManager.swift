//
//  NetworkSessionManager.swift
//
//
//  Created by Michael Artuerhof on 27.10.2021.
//

import Foundation

public protocol NetworkSessionManager {
    typealias CompletionHandler = (Data?, URLResponse?, Error?) -> Void

    func request(
        _ request: URLRequest,
        completion: @escaping CompletionHandler
    ) -> NetworkCancellable
}

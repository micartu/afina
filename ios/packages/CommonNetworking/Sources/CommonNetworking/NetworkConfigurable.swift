//
//  NetworkConfigurable.swift
//
//
//  Created by Michael Artuerhof on 27.10.2021.
//

import Foundation

public protocol NetworkConfigurable {
    var baseURL: URL { get }
    var headers: [String: String] { get }
    var queryParameters: [String: String] { get }
    var additionalHeaders: [String: String]? { get }
}

public extension NetworkConfigurable {
    var additionalHeaders: [String: String]? { nil }
}

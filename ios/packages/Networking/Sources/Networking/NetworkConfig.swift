//
//  NetworkConfig.swift
//  App
//
//  Created by Oleh Kudinov on 01.10.18.
//

import CommonNetworking
import Foundation

public struct ApiDataNetworkConfig: NetworkConfigurable {
    public var baseURL: URL {
        baseURLGen()
    }

    public var additionalHeaders: [String: String]? {
        additionalHeadersGen?()
    }

    public let baseURLGen: () -> URL
    public let verbose: Bool
    public let headers: [String: String]
    public let queryParameters: [String: String]
    public let additionalHeadersGen: (() -> [String: String])?

    public init(
        baseURL: @escaping () -> URL,
        verbose: Bool = false,
        headers: [String: String] = Defaults.headers,
        additionalHeadersGen: (() -> [String: String])? = nil,
        queryParameters: [String: String] = [:]
    ) {
        baseURLGen = baseURL
        self.verbose = verbose
        self.headers = headers
        self.additionalHeadersGen = additionalHeadersGen
        self.queryParameters = queryParameters
    }
}

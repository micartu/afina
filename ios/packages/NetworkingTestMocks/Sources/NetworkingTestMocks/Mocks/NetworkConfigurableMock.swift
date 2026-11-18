//
//  NetworkConfigurableMock.swift
//  AppTests
//
//  Created by Oleh Kudinov on 16.08.19.
//

import CommonNetworking
import Foundation

public class NetworkConfigurableMock: NetworkConfigurable {
    public var baseURL: URL
    public var headers: [String: String]
    public var queryParameters: [String: String]

    public init(
        baseURL: URL = URL(string: "https://mock.test.com") ?? URL(fileURLWithPath: "."),
        headers: [String: String] = [:],
        queryParameters: [String: String] = [:]
    ) {
        self.baseURL = baseURL
        self.headers = headers
        self.queryParameters = queryParameters
    }
}

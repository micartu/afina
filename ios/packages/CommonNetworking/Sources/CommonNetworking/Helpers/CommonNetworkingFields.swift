//
//  CommonNetworkingFields.swift
//  CommonNetworking
//
//  Created by Michael Artuerhof on 21.10.2024.
//
import Foundation

public protocol CommonNetworkingFields {}

public extension CommonNetworkingFields {
    var netStamp: Int {
        Int(Date().timeIntervalSince1970)
    }

    var netDefaults: (headers: [String: String], stamp: Int) {
        (
            Defaults.headers,
            netStamp
        )
    }
}

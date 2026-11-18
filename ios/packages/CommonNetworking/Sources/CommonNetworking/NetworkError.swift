//
//  NetworkError.swift
//
//
//  Created by Evgeniy Smolyakov on 30.12.2021.
//

import Foundation

private func descr(error: Error) -> String {
    var des = ""
    if let error = error as? DataTransferError {
        switch error {
        case .qRator:
            des += "qrator"
        case .noResponse:
            des += "noresponse"
        case let .parsing(par):
            des += "parsing: \(par)"
        case let .networkFailure(networkError):
            des += "netfailure: " + networkError.localizedDescription
        case let .resolvedNetworkFailure(error):
            des += "resolvedNetworkFailure: \(error)"
        }
    }
    return des
}

public enum DataTransferError: Error, LocalizedError {
    case qRator
    case noResponse
    case parsing(Error)
    case networkFailure(NetworkError)
    case resolvedNetworkFailure(Error)

    var description: String {
        return "DataTransferError: " + descr(error: self)
    }

    public var errorDescription: String? {
        return description
    }
}

public enum NetworkError: Error, LocalizedError {
    case error(statusCode: Int, data: Data?, description: String?)
    case notConnected
    case auth(explanation: String)
    case cancelled
    case generic(Error)
    case urlGeneration
    case timeout

    var description: String {
        var des = ""
        switch self {
        case let .error(statusCode, data, description):
            des += "status: \(statusCode); " +
                " data: \(String(data: data ?? Data(), encoding: .utf8) ?? "")" +
                " descr: \(description ?? "?")"
        case .notConnected:
            des += "notConnected"
        case let .auth(explanation):
            des += "auth: \(explanation)"
        case .cancelled:
            des += "cancelled"
        case let .generic(gen):
            if let transf = gen as? DataTransferError {
                des += descr(error: transf)
            } else {
                des += "generic: \(gen)"
            }
        case .urlGeneration:
            des += "urlGeneration"
        case .timeout:
            des += "timeOut"
        }
        return des
    }

    public var errorDescription: String? {
        return description
    }
}

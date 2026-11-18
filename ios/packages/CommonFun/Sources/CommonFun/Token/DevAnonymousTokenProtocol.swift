//
//  AnonymousTokenProtocol.swift
//
//
//  Created by Michael Artuerhof on 02.04.2024.
//

import Foundation

public protocol AnonymousTokenProtocol {}

public extension AnonymousTokenProtocol {
    func isRoleAnonymousIn(_ jwt: String?) -> Bool? {
        guard let parsedToken: Token = decodeToken(jwt) else { return nil }
        return parsedToken.roles.contains(const.roleAnonymous)
    }
}

private enum const {
    static let roleAnonymous = "ROLE_ANONYMOUS"
}

private struct Token: Decodable {
    let roles: [String]
}

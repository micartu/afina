//
//  TokenRefreshHandlerProtocol.swift
//
//
//  Created by Michael Artuerhof on 06.11.2021.
//

import Foundation

public protocol TokenRefreshHandlerProtocol {
    func refreshToken(completion: @escaping ((Error?) -> Void))
}

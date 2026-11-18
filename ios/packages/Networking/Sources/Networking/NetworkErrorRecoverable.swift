//
//  NetworkErrorRecoverable.swift
//
//
//  Created by Michael Artuerhof on 15.08.2024.
//

import Foundation

public protocol NetworkErrorRecoverable {
    func recover(error: Error, data: Data?, completion: @escaping (Error?) -> Void)
}

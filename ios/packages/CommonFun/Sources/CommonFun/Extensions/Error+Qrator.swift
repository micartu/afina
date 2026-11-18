//
//  Error+Qrator.swift
//  CommonFun
//
//  Created by Michael Artuerhof on 06.10.2025.
//

import Foundation

public extension Error {
    var isQrator: Bool {
        let descr = localizedDescription
        return !descr.contains(Const.err.fields.tokenExpired) &&
        descr.contains(Const.err.fields.qrator)
    }
}

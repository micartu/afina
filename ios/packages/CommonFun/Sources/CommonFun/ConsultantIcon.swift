//
//  ConsultantIcon.swift
//  CommonFun
//
//  Created by Michael Artuerhof on 24.02.2026.
//

import Foundation

public var checkIfConsultantAvailableCallback: (() -> Bool)?

public func isChatIconBasedOnDayTime() -> Bool {
     checkIfConsultantAvailableCallback?() == true
}

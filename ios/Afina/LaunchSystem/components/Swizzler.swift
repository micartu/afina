//
//  Swizzler.swift
//  Afina
//
//  Created by Michael Artuerhof on 15.11.2026.
//

import SwiftUI

final class Swizzler {}

extension Swizzler: AppDelegateProtocol {
    func initModule(
        application _: Application,
        options _: NSDictionary?
    ) -> Bool {
        return true
    }
}

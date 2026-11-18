//
//  DIAssembler.swift
//  Afina
//
//  Created by Michael Artuerhof on 15.11.2026.
//

import SwiftUI

final class DIAssembler {}

extension DIAssembler: AppDelegateProtocol {
    func initModule(
        application _: Application,
        options _: NSDictionary?
    ) -> Bool {
        DependencyInjection.boot()
        return true
    }
}

private extension DIAssembler {
}

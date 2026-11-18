//
//  AtlantisInit.swift
//  Afina
//
//  Created by Michael Artuerhof on 17.11.2026.
//

import Atlantis
import SwiftUI

final class AtlantisInit {}

extension AtlantisInit: AppDelegateProtocol {
    func initModule(
        application _: Application,
        options _: NSDictionary?
    ) -> Bool {
        Atlantis.start()
        return true
    }
}

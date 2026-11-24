//
//  FirebaseInit.swift
//  Afina
//
//  Created by Michael Artuerhof on 24.11.2026.
//

import Firebase
import SwiftUI

final class FirebaseInit {}

extension FirebaseInit: AppDelegateProtocol {
    func initModule(
        application _: Application,
        options _: NSDictionary?
    ) -> Bool {
        // Firebase‌ ‌debugView‌ ‌for‌ ‌AdHoc
        if AppConfigurationBase.isTestFlight && !AppConfigurationBase.isDebug {
            var arguments = ProcessInfo.processInfo.arguments
            arguments.append("-FIRDebugEnabled")
            arguments.append("-FIRAnalyticsDebugEnabled")
            ProcessInfo.processInfo.setValue(arguments, forKey: "arguments")
        }

        // initialize a firebase instance but only once,
        // otherwise we'll face the exception!
        FirebaseApp.configure()
        return true
    }
}
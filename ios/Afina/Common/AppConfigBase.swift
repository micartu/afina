//
//  AppConfigBase.swift
//  Afina
//
//  Created by Michael Artuerhof on 24.11.2026.
//

import Foundation

public class AppConfigurationBase {
#if targetEnvironment(simulator)
    public static var isDebug = true
#else
#if DEBUG
    public static var isDebug = true
#else
    public static var isDebug = false
#endif
#endif
    
#if targetEnvironment(simulator)
    public static var isSimulator = true
#else
    public static var isSimulator = false
#endif
    
    public static let isTestFlight = Bundle.main.appStoreReceiptURL?
        .lastPathComponent == "sandboxReceipt"
}

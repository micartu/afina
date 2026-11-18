//
//  AppDelegateProtocol.swift
//  Afina
//
//  Created by Michael Artuerhof on 15.11.2026.
//

import SwiftUI

protocol Application {
}

protocol UserActivityRestoring {
}

struct AppRestorationDescr {
    let app: Application
    let userActivity: NSUserActivity
    let handler: ([UserActivityRestoring]?) -> Void
}

protocol AppDelegateProtocol {
    func initModule(application: Application, options: NSDictionary?) -> Bool
    var deinitModule: ((Application) -> Void)? { get }
    var backgroundMethod: ((Application) -> Void)? { get }
    var foregroundMethod: ((Application) -> Void)? { get }
    var didBecomeActive: ((Application) -> Void)? { get }
    var didRegisterForPushes: ((Application, Data) -> Void)? { get }
    var continueUserActivity: ((AppRestorationDescr) -> Bool)? { get }
    var remoteNotification: (([AnyHashable: Any]) -> Void)? { get }
    var neededAfterInit: Bool { get }
    var canOpenURL: ((Application, URL, NSDictionary?) -> Bool)? {
        get
    }
}

// do not return methods by default
extension AppDelegateProtocol {
    /// by default the module is usually only used for initialization
    /// for a system at start
    var neededAfterInit: Bool {
        return false
    }

    var description: String {
        String(describing: self)
    }

    var backgroundMethod: ((Application) -> Void)? {
        return nil
    }

    var foregroundMethod: ((Application) -> Void)? {
        return nil
    }

    var didBecomeActive: ((Application) -> Void)? {
        return nil
    }

    var continueUserActivity: ((AppRestorationDescr) -> Bool)? {
        return nil
    }

    var remoteNotification: (([AnyHashable: Any]) -> Void)? {
        return nil
    }

    var didRegisterForPushes: ((Application, Data) -> Void)? {
        return nil
    }

    var canOpenURL: ((Application, URL, NSDictionary?) -> Bool)? {
        return nil
    }

    var deinitModule: ((Application) -> Void)? {
        return nil
    }
}

#if os(iOS) || os(xrOS)
extension UIApplication: Application {}
#else
extension NSApplication: Application {}
#endif

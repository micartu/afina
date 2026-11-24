//
//  AppDelegate.swift
//  Afina
//
//  Created by Michael Artuerhof on 15.11.2026.
//

import SwiftUI

final class AppDelegate: NSObject {
    var delegates: [AppDelegateProtocol] = [
        Swizzler(),
        Appearances(),
        FirebaseInit(),
        DIAssembler()
    ]
    var notificationHandler: (String) -> Void = { _ in }
    
    override init() {
        super.init()
        setupDelegates()
    }
}

#if os(iOS) || os(xrOS)
extension AppDelegate: UIApplicationDelegate {
}
#else
extension AppDelegate: NSApplicationDelegate {
}
#endif

#if os(iOS)
extension AppDelegate {
    func application(_ application: UIApplication,
                     willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        return appDidFinishLaunching(
            application,
            didFinishLaunchingWithOptions: launchOptions as NSDictionary?
        )
    }
    
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        for ind in delegates.indices.reversed() {
            let del = delegates[ind]
            del.didRegisterForPushes?(
                application,
                deviceToken
            )
        }
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print(error.localizedDescription)
    }
}
#else
extension AppDelegate {
    func applicationDidFinishLaunching(
        _ notification: Notification
    ) {
        _ = appDidFinishLaunching(
            NSApplication.shared,
            didFinishLaunchingWithOptions: nil
        )
    }
    
    func application(
        _ application: NSApplication,
        didReceiveRemoteNotification userInfo: [String : Any]
    ) {
        for del in delegates {
            del.remoteNotification?(userInfo)
        }
    }
    
    func application(
        _ application: NSApplication,
        open urls: [URL]
    ) {
        urls.forEach({
            _ = applicationCanOpen(application, open: $0)
        })
    }
}
#endif

// MARK: - common part

extension AppDelegate {
    func setupDelegates() {
        let installAtlantis: Bool
#if ALPHA || DEBUG
        installAtlantis = true
#else
        installAtlantis = false
#endif
        if installAtlantis {
            delegates.append(AtlantisInit())
        }
    }
    
    func appDidFinishLaunching(
        _ app: Application,
        didFinishLaunchingWithOptions launchOptions: NSDictionary?
    ) -> Bool {
        for ind in delegates.indices.reversed() {
            let del = delegates[ind]
            if !del.initModule(application: app, options: launchOptions) {
                print("Problem occured while loading a delegate: \(del.description)")
                return false
            }
            if !del.neededAfterInit {
                delegates.remove(at: ind)
            }
        }
        return true
    }
    
    func applicationCanOpen(
        _ app: Application,
        open url: URL,
        options: NSDictionary? = nil
    ) -> Bool {
        var canOpen = false
        for del in delegates where del.canOpenURL?(app, url, options) == true {
            canOpen = true
            break
        }
        return canOpen
    }
}

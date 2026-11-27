//
//  AppComponent.swift
//  Afina
//

import Caching
import CommonFun
import KeyValueStorage
import NeedleFoundation
import AfinaNet
import StorageKit
import SwiftUI

final class AppComponent: BootstrapComponent {
    var lock = NSRecursiveLock()

    public var timer: Timerable {
        shared { TimerService() }
    }

    public var cache: Storage {
        shared { Module.initialize() }
    }

    public var storage: KeyValueStorageService {
        shared {
            guard let kv = KeyValueStorage(suiteName: nil) else {
                fatalError("Couldn't create default KeyValueStorage")
            }
            return kv
        }
    }

    // MARK: finance

    public var apiConfiguration: ApiServiceConfiguration {
        shared {
            guard let config = EnvironmentConfiguration.current else {
                return ApiServiceConfiguration.local
            }
            return config
        }
    }

    public var authService: AuthService {
        shared {
            AuthService(config: apiConfiguration, store: DefaultAuthTokenStore(storage: storage))
        }
    }

    public var financeApiService: FinanceApiService {
        shared {
            FinanceApiService(config: apiConfiguration, auth: authService)
        }
    }

    public var financeCache: FinanceCache {
        shared {
            CoreDataFinanceCache()
        }
    }

    public var syncService: SyncService {
        shared {
            SyncService(cache: financeCache, remote: FinanceRemoteBridge(api: financeApiService))
        }
    }

    /// the user's preference from the Statistics tab ("sync with the cloud")
    public var syncPreferences: SyncPreferences {
        shared {
            SyncPreferences(storage: storage)
        }
    }

    /// the interface language picked in the Statistics tab
    public var languagePreferences: LanguagePreferences {
        shared {
            LanguagePreferences(storage: storage)
        }
    }

    nonisolated override init() {
        super.init()
    }
}

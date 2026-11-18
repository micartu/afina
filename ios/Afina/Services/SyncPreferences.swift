//
//  SyncPreferences.swift
//  Afina
//

import Combine
import Foundation
import KeyValueStorage

/// "Sync with the cloud" switch from the Statistics tab. Off by default.
final class SyncPreferences: ObservableObject {
    @Published
    var syncEnabled: Bool {
        didSet {
            guard oldValue != syncEnabled else { return }
            container.value = syncEnabled
        }
    }

    @Published
    var lastSyncDate: Date? {
        didSet {
            dateContainer.value = lastSyncDate
        }
    }

    private let container: KeyValueContainer<Bool>
    private let dateContainer: KeyValueContainer<Date>

    init(storage: KeyValueStorageService) {
        container = KeyValueContainer(storage: storage, key: "afina.sync.enabled", defaultValue: false)
        dateContainer = KeyValueContainer(storage: storage, key: "afina.sync.lastDate")
        syncEnabled = container.value ?? false
        lastSyncDate = dateContainer.value
    }
}

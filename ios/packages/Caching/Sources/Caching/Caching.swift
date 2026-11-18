import Foundation
@_exported import StorageKit

public enum Module {
    static let model = "CachingModel"
    /// main init function of the module,
    /// creates storage associated with generated entity classes
    public static func initialize() -> Storage {
        return StorageKit.addStorage(
            type: .coreDataBundled(
                dataModelName: model,
                bundle: Bundle.module
            )
        )
    }

    /// could be used for tests
    public static func initializeInMemory() -> Storage {
        return StorageKit.addStorage(
            type: .coreDataInMemoryBundled(
                dataModelName: model,
                bundle: Bundle.module
            )
        )
    }
}

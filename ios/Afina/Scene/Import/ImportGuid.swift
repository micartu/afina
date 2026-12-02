//
//  ImportGuid.swift
//  Afina
//

import CryptoKit
import Foundation

/// Builds the deterministic ids the import needs.
///
/// The API service takes every id as a `Guid`, so a record an import creates on
/// the device cannot use a readable slug. Hashing the name into the sixteen
/// bytes of a UUID keeps the id stable between launches and installs while the
/// payload stays a value the service accepts.
enum ImportGuid {
    /// A name hashed into a UUID. The version and variant bits are set so the
    /// result is a well formed name based (v5) UUID and not merely random bytes.
    static func make(from name: String) -> String {
        let digest = SHA256.hash(data: Data(name.utf8))

        var bytes = Array(digest.prefix(16))
        // version 5, RFC 4122 variant
        bytes[6] = (bytes[6] & 0x0f) | 0x50
        bytes[8] = (bytes[8] & 0x3f) | 0x80

        return String(
            format: "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        )
    }
}

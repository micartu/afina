package com.bearmoni.afina.data.importing

import java.security.MessageDigest

/**
 * Builds the deterministic ids the import needs.
 *
 * The API service takes every id as a `Guid`, so a record an import creates on
 * the device cannot use a readable slug. Hashing the name into the sixteen
 * bytes of a UUID keeps the id stable between launches and installs while the
 * payload stays a value the service accepts.
 *
 * Port of `ImportGuid.swift`.
 */
object ImportGuid {
    /**
     * A name hashed into a UUID. The version and variant bits are set so the
     * result is a well formed name based (v5) UUID and not merely random bytes.
     */
    fun make(name: String): String {
        val digest =
            MessageDigest
                .getInstance("SHA-256")
                .digest(name.toByteArray(Charsets.UTF_8))

        val bytes = digest.copyOfRange(0, 16)
        // version 5, RFC 4122 variant
        bytes[6] = ((bytes[6].toInt() and 0x0f) or 0x50).toByte()
        bytes[8] = ((bytes[8].toInt() and 0x3f) or 0x80).toByte()

        return buildString(36) {
            for (index in 0 until 16) {
                if (index == 4 || index == 6 || index == 8 || index == 10) append('-')
                append("%02x".format(bytes[index].toInt() and 0xff))
            }
        }
    }
}
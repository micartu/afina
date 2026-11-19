package com.bearmoni.afina.data.local

import android.content.SharedPreferences
import com.bearmoni.afina.data.auth.AuthTokenStore
import com.bearmoni.afina.data.remote.AuthToken
import com.bearmoni.afina.data.remote.LoggedInUser
import java.time.Instant

/**
 * Persists the tokens between application launches so that the app can restore
 * its session without asking the user for the password again.
 *
 * The Swift app used a generic `KeyValueStorage`; here the two containers are
 * plain preference entries with the very same keys.
 */
class DefaultAuthTokenStore(private val prefs: SharedPreferences) : AuthTokenStore {

    override var token: AuthToken?
        get() {
            val access = prefs.getString(KEY_TOKEN_ACCESS, null) ?: return null
            val expires = prefs.getLong(KEY_TOKEN_EXPIRES, 0L)
            return AuthToken(
                accessToken = access,
                refreshToken = prefs.getString(KEY_TOKEN_REFRESH, null),
                tokenType = prefs.getString(KEY_TOKEN_TYPE, "Bearer"),
                expiresAt = if (expires > 0) Instant.ofEpochMilli(expires) else null
            )
        }
        set(value) {
            prefs.edit().apply {
                if (value == null) {
                    remove(KEY_TOKEN_ACCESS)
                    remove(KEY_TOKEN_REFRESH)
                    remove(KEY_TOKEN_TYPE)
                    remove(KEY_TOKEN_EXPIRES)
                } else {
                    putString(KEY_TOKEN_ACCESS, value.accessToken)
                    putString(KEY_TOKEN_REFRESH, value.refreshToken)
                    putString(KEY_TOKEN_TYPE, value.tokenType)
                    putLong(KEY_TOKEN_EXPIRES, value.expiresAt?.toEpochMilli() ?: 0L)
                }
            }.apply()
        }

    override var user: LoggedInUser?
        get() {
            val login = prefs.getString(KEY_USER_LOGIN, null) ?: return null
            return LoggedInUser(
                login = login,
                email = prefs.getString(KEY_USER_EMAIL, null),
                name = prefs.getString(KEY_USER_NAME, null)
            )
        }
        set(value) {
            prefs.edit().apply {
                if (value == null) {
                    remove(KEY_USER_LOGIN)
                    remove(KEY_USER_EMAIL)
                    remove(KEY_USER_NAME)
                } else {
                    putString(KEY_USER_LOGIN, value.login)
                    putString(KEY_USER_EMAIL, value.email)
                    putString(KEY_USER_NAME, value.name)
                }
            }.apply()
        }

    override fun clear() {
        token = null
        user = null
    }

    private companion object {
        const val KEY_TOKEN_ACCESS = "afina.auth.token.access"
        const val KEY_TOKEN_REFRESH = "afina.auth.token.refresh"
        const val KEY_TOKEN_TYPE = "afina.auth.token.type"
        const val KEY_TOKEN_EXPIRES = "afina.auth.token.expires"
        const val KEY_USER_LOGIN = "afina.auth.user.login"
        const val KEY_USER_EMAIL = "afina.auth.user.email"
        const val KEY_USER_NAME = "afina.auth.user.name"
    }
}

/**
 * "Sync with the cloud" switch from the Statistics tab. Off by default.
 * Port of `Afina/Services/SyncPreferences.swift`.
 */
class SyncPreferences(private val prefs: SharedPreferences) {

    var syncEnabled: Boolean
        get() = prefs.getBoolean(KEY_SYNC_ENABLED, false)
        set(value) = prefs.edit().putBoolean(KEY_SYNC_ENABLED, value).apply()

    var lastSyncDate: Instant?
        get() = prefs.getLong(KEY_LAST_SYNC, 0L).takeIf { it > 0 }?.let { Instant.ofEpochMilli(it) }
        set(value) {
            prefs.edit().apply {
                if (value == null) remove(KEY_LAST_SYNC) else putLong(KEY_LAST_SYNC, value.toEpochMilli())
            }.apply()
        }

    private companion object {
        const val KEY_SYNC_ENABLED = "afina.sync.enabled"
        const val KEY_LAST_SYNC = "afina.sync.lastDate"
    }
}

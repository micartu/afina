package com.bearmoni.afina.data.remote

import java.time.Instant

// MARK: - token

data class AuthToken(
    val accessToken: String,
    val refreshToken: String?,
    val tokenType: String? = "Bearer",
    val expiresAt: Instant?
) {
    /** a token which is about to expire is refreshed a bit earlier */
    fun isValid(leewaySeconds: Long = 30): Boolean {
        val expiry = expiresAt ?: return true
        return expiry.epochSecond - Instant.now().epochSecond > leewaySeconds
    }
}

// MARK: - user

data class LoggedInUser(
    val login: String,
    val email: String?,
    val name: String?
) {
    val displayName: String
        get() = name ?: email ?: login
}

// MARK: - errors

sealed class AuthError(message: String) : Exception(message) {
    data object InvalidCredentials : AuthError("Wrong login or password.")
    data object Unauthorized : AuthError("The session is no longer valid. Please sign in again.")
    class Network(val detail: String) : AuthError("Network problem: $detail")
    data object InvalidResponse : AuthError("The server returned an unexpected response.")
    data object MissingConfiguration : AuthError("The API service is not configured.")
    data object RefreshFailed : AuthError("Could not refresh the session. Please sign in again.")
}

/** Envelope of the API service: `Result<T>` from `AfinApp.Data.Shared`. */
open class ApiFailure(message: String) : Exception(message) {
    class Http(val status: Int, val detail: String?) : ApiFailure("HTTP $status")
    class Transport(val detail: String) : ApiFailure("Network problem: $detail")
    class Decoding(val detail: String) : ApiFailure("Unexpected response: $detail")

    val statusCode: Int? get() = (this as? Http)?.status
}

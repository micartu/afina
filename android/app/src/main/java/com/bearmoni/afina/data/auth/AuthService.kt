package com.bearmoni.afina.data.auth

import com.bearmoni.afina.data.remote.ApiFailure
import com.bearmoni.afina.data.remote.ApiJson
import com.bearmoni.afina.data.remote.ApiServiceConfiguration
import com.bearmoni.afina.data.remote.AuthError
import com.bearmoni.afina.data.remote.AuthToken
import com.bearmoni.afina.data.remote.HttpTransport
import com.bearmoni.afina.data.remote.KeycloakErrorResponse
import com.bearmoni.afina.data.remote.LoggedInUser
import com.bearmoni.afina.data.remote.TokenResponse
import com.bearmoni.afina.data.remote.UserInfoResponse
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import okhttp3.Request
import java.net.URLEncoder
import java.time.Instant

/** Persists the tokens between application launches. */
interface AuthTokenStore {
    var token: AuthToken?
    var user: LoggedInUser?
    fun clear()
}

/**
 * Keycloak "resource owner password" grant behind the app login screen.
 * The tokens are kept in the token store so the app works autonomously after
 * the very first successful login.
 *
 * Port of `AfinaNet/Auth/AuthService.swift`.
 */
class AuthService(
    private val config: ApiServiceConfiguration,
    private val store: AuthTokenStore,
    private val transport: HttpTransport,
    private val onSessionExpired: () -> Unit = {}
) {
    private val refreshLock = Mutex()

    /** Notified when the stored session cannot be used anymore. */
    var sessionExpiredListener: (() -> Unit)? = onSessionExpired

    val currentUser: LoggedInUser?
        get() = store.user

    /** the bearer value for authenticated API calls */
    fun tokenForRequests(): String? = store.token?.accessToken

    val hasSession: Boolean
        get() = store.token != null

    fun restore(): LoggedInUser? = if (store.token != null) store.user else null

    fun logout() {
        store.clear()
    }

    // login ------------------------------------------------------------------

    /**
     * Resource-owner-password login. The token request is form encoded exactly like
     * `scripts/kc-login.sh`: credentials travel as body fields (`client_id`,
     * `client_secret`), never as an HTTP Basic header. Sending both at once makes
     * Keycloak answer `invalid_client`, which surfaced as a bogus
     * "Invalid user credentials" message.
     */
    suspend fun login(login: String, password: String): LoggedInUser {
        val form = buildList {
            add("grant_type" to "password")
            add("client_id" to config.clientId)
            if (config.clientSecret.isNotEmpty()) add("client_secret" to config.clientSecret)
            add("username" to login)
            add("password" to password)
            add("scope" to LOGIN_SCOPE)
        }
        val request = Request.Builder()
            .url(config.tokenUrl)
            .post(HttpTransport.formBody(formEncode(form)))
            .build()

        val response = transport.execute(request)
        if (response.status !in 200..299) {
            val error = response.body
                ?.let { runCatching { ApiJson.decodeFromString<KeycloakErrorResponse>(it) }.getOrNull() }
            // `invalid_grant` means wrong user/password; `invalid_client` means the
            // app's own client id/secret is wrong - never blame the user for that.
            if (error?.error == "invalid_grant" || response.status == 401) {
                throw AuthError.InvalidCredentials
            }
            throw AuthError.Network(error?.errorDescription ?: detailOf(response, error))
        }
        val tokens = response.body
            ?.let { runCatching { ApiJson.decodeFromString<TokenResponse>(it) }.getOrNull() }
            ?: throw AuthError.Network("The token response could not be read.")
        store.token = tokens.asToken()
        return loadUser()
    }

    private suspend fun loadUser(): LoggedInUser {
        val token = store.token ?: throw AuthError.InvalidCredentials
        val request = Request.Builder()
            .url(config.userInfoUrl)
            .apply { HttpTransport.bearer(token.accessToken)?.let { header("Authorization", it) } }
            .build()
        val response = transport.execute(request)
        if (response.status !in 200..299) {
            throw AuthError.Network("HTTP ${response.status}")
        }
        val user = response.body
            ?.let { runCatching { ApiJson.decodeFromString<UserInfoResponse>(it) }.getOrNull() }
            ?.asUser()
            ?: LoggedInUser(login = "user", email = null, name = null)
        store.user = user
        return user
    }

    // refresh ----------------------------------------------------------------

    /**
     * Refreshes the access token. Several parallel calls are serialised and
     * share the result (the `NSLock` in the Swift implementation).
     */
    suspend fun refresh(): AuthToken = refreshLock.withLock {
        val refreshToken = store.token?.refreshToken
        if (refreshToken.isNullOrEmpty()) {
            handleExpiredSession()
            throw AuthError.RefreshFailed
        }

        val form = buildList {
            add("grant_type" to "refresh_token")
            add("client_id" to config.clientId)
            if (config.clientSecret.isNotEmpty()) add("client_secret" to config.clientSecret)
            add("refresh_token" to refreshToken)
        }
        val request = Request.Builder()
            .url(config.tokenUrl)
            .post(HttpTransport.formBody(formEncode(form)))
            .build()

        val response = runCatching { transport.execute(request) }.getOrElse {
            handleExpiredSession()
            throw AuthError.RefreshFailed
        }
        val decoded = response.body
            ?.let { runCatching { ApiJson.decodeFromString<TokenResponse>(it) }.getOrNull() }
        if (response.status !in 200..299 || decoded == null) {
            handleExpiredSession()
            throw AuthError.RefreshFailed
        }

        var refreshed = decoded.asToken()
        if (refreshed.refreshToken == null) {
            refreshed = refreshed.copy(refreshToken = refreshToken)
        }
        store.token = refreshed
        return refreshed
    }

    // session expiry ---------------------------------------------------------

    /** Reports that the API service rejected the stored session. */
    fun notifySessionExpired() {
        handleExpiredSession()
    }

    /** Drops the unusable tokens and tells the app to ask for the password again. */
    private fun handleExpiredSession() {
        if (store.token == null) return
        store.clear()
        sessionExpiredListener?.invoke()
    }

    // helpers ----------------------------------------------------------------

    /** fallback text when Keycloak does not send an `error_description` */
    private fun detailOf(
        response: HttpTransport.Response,
        error: KeycloakErrorResponse?
    ): String = when (error?.error) {
        "invalid_client" -> "The app's Keycloak client is not configured correctly."
        "unauthorized_client" -> "This Keycloak client may not use the password grant."
        else -> "HTTP ${response.status}"
    }

    private fun formEncode(items: List<Pair<String, String>>): String =
        items.joinToString("&") { (key, value) ->
            URLEncoder.encode(key, "UTF-8") + "=" + URLEncoder.encode(value, "UTF-8")
        }

    companion object {
        /** the scopes `kc-login.sh` asks for; the API checks `email` and `profile` */
        private const val LOGIN_SCOPE = "openid email profile"

        fun mapFailure(error: Throwable): Throwable = when (error) {
            is AuthError -> error
            is ApiFailure.Transport -> AuthError.Network(error.detail)
            else -> error
        }

        fun expiryFromNow(seconds: Long): Instant = Instant.now().plusSeconds(seconds)
    }
}

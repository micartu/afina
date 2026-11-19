package com.bearmoni.afina.data.remote

import com.bearmoni.afina.BuildConfig

/**
 * Everything needed to talk to the identity provider and the API service.
 * Mirrors `ApiServiceConfiguration` from `AfinaNet/Auth/OAuthModels.swift`.
 */
data class ApiServiceConfiguration(
    val keycloakUrl: String,
    val realm: String,
    val clientId: String,
    val clientSecret: String,
    val apiBaseUrl: String
) {
    val tokenUrl: String
        get() = keycloakUrl.trimEnd('/') + "/realms/$realm/protocol/openid-connect/token"

    val userInfoUrl: String
        get() = keycloakUrl.trimEnd('/') + "/realms/$realm/protocol/openid-connect/userinfo"

    companion object {
        /** emulator localhost, tunneled to the host with `adb reverse` */
        val local = ApiServiceConfiguration(
            keycloakUrl = "http://localhost:8080",
            realm = "afinapp",
            clientId = "webfrontend",
            clientSecret = "O94wFQrYPY4Eg2AZvMUQFR71203FwC1r",
            apiBaseUrl = "http://localhost:5455"
        )

        /** values injected by the Gradle build (`gradle.properties`) */
        fun fromBuild(): ApiServiceConfiguration = ApiServiceConfiguration(
            keycloakUrl = BuildConfig.KEYCLOAK_URL,
            realm = BuildConfig.KEYCLOAK_REALM,
            clientId = BuildConfig.KEYCLOAK_CLIENT_ID,
            clientSecret = BuildConfig.KEYCLOAK_CLIENT_SECRET,
            apiBaseUrl = BuildConfig.API_BASE_URL
        )
    }
}

//
//  EnvironmentConfiguration.swift
//  Afina
//

import Foundation
import AfinaNet

/// Reads the API service endpoints from Info.plist so the same build can point
/// to a local Aspire host or a deployed instance.
enum EnvironmentConfiguration {
    static var current: ApiServiceConfiguration? {
        let info = Bundle.main.infoDictionary ?? [:]
        let apiString = (info["AfinaApiBaseURL"] as? String) ?? "http://localhost:5455"
        let keycloakString = (info["AfinaKeycloakURL"] as? String) ?? "http://localhost:8080"
        let realm = (info["AfinaKeycloakRealm"] as? String) ?? "afinapp"
        let clientId = (info["AfinaKeycloakClientId"] as? String) ?? "webfrontend"
        let clientSecret = (info["AfinaKeycloakClientSecret"] as? String) ?? ""

        guard let api = URL(string: apiString), let keycloak = URL(string: keycloakString) else {
            return nil
        }
        return ApiServiceConfiguration(
            keycloakURL: keycloak,
            realm: realm,
            clientId: clientId,
            clientSecret: clientSecret,
            apiBaseURL: api
        )
    }
}

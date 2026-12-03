//
//  Defaults.swift
//
//
//  Created by Michael Artuerhof on 26.10.2021.
//

import Foundation

public enum Defaults {
    public static let headers = [
        contentType: jsonType,
        userAgent: UserAgent.userAgent,
        accept: jsonType
    ]
    public static let cookie = "cookie"
    public static let accept = "Accept"
    public static let userAgent = "User-Agent"
    public static let jsonType = "application/json"
    public static let xformType = "application/x-www-form-urlencoded"
    public static let contentType = "Content-Type"
    public static let authorization = "Authorization"
    public static let refresh = "refresh_token"
    public static let bearer = "Bearer "
    public static let language = "Accept-Language"
    public static let utc = TimeZone.current.abbreviation()?.replacingOccurrences(of: "GMT", with: "UTC") ?? ""
}

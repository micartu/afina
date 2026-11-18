//
//  LanguagesUsageProtocol.swift
//  LocaFun
//
//  Created by Michael Artuerhof on 03.06.2025.
//

public protocol LanguagesUsageProtocol {
    var supportedLanguages: [LangDesc] { get }
    var currentLanguageID: LocalizationFile { get }
}

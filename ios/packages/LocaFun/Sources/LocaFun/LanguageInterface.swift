//
//  LanguageInterface.swift
//
//
//  Created by Michael Artuerhof on 26.12.2023.
//

import Foundation

/// @mockable
public protocol LanguageInterface {
    var lang: LocalizationFile { get }
    var bundleName: String { get }
    var toolbarLogoName: String { get }
}

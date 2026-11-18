//
//  String+localization.swift
//  BORK
//
//  Created by Michael Artuerhof on 29.05.21.
//  Copyright © 2021 Bork. All rights reserved.
//

import Foundation

public extension String {
    var defLocalized: String {
        NSLocalizedString(self, comment: "")
    }

    var localized: String {
        if let name = Language.ui?.bundleName {
            guard let bundlePath = Bundle.main.path(forResource: name, ofType: "lproj"),
                  let bundle = Bundle(path: bundlePath)
            else {
                return defLocalized
            }
            return NSLocalizedString(self, tableName: nil, bundle: bundle, comment: "")
        }
        return defLocalized
    }
}

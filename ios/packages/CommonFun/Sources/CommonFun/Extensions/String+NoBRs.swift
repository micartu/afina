//
//  String+NoBRs.swift
//
//
//  Created by Michael Artuerhof on 19.12.2022.
//

import Foundation

public extension String {
    var noBRs: String {
        noBRs(with: "\n")
    }

    func noBRs(with sep: String) -> String {
        replacingOccurrences(
            of: "<br\\s*/?>",
            with: sep,
            options: [.regularExpression, .caseInsensitive]
        )
    }
}

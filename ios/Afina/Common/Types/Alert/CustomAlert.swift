//
//  CustomAlert.swift
//  Afina
//

import Foundation

struct CustomAlert: AlertDisplayable {
    var title: String
    var message: String?
    var buttons: [AlertButton]

    init(title: String, message: String? = nil, buttons: [AlertButton]) {
        self.title = title
        self.message = message
        self.buttons = buttons
    }

    static func ok(title: String, message: String? = nil) -> CustomAlert {
        CustomAlert(
            title: title,
            message: message,
            buttons: [.cancelButton(title: L10n.t("common.ok"))]
        )
    }
}

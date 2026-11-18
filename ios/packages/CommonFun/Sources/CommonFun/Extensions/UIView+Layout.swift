//
//  UIView+Layout.swift
//
//
//  Created by Alexey Vorobyov on 26.07.2022.
//

#if os(iOS)
import UIKit

public extension UIView {
    func layoutEquals(to view: UIView) {
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor),
            view.trailingAnchor.constraint(equalTo: trailingAnchor),
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    func addSubviews(_ subviews: UIView...) {
        subviews.forEach { addSubview($0) }
    }
}
#endif
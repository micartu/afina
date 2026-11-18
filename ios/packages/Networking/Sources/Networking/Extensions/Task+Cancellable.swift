//
//  Task+Cancellable.swift
//  Networking
//
//  Created by Michael Artuerhof on 10.10.2025.
//

import Foundation

extension Task: @retroactive NetworkCancellable {}

//
//  WeakTimerDelegate.swift
//
//
//  Created by Michael Artuerhof on 08.07.2022.
//

import Foundation

final class WeakTimerDelegate {
    weak var timerDelegate: TimerableDelegate?

    init(timerDelegate: TimerableDelegate) {
        self.timerDelegate = timerDelegate
    }
}

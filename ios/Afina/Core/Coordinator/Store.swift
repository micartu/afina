//
//  Store.swift
//  Afina
//

import Foundation

protocol Store {
    associatedtype State
    associatedtype Action

    @MainActor var state: State { get }

    @MainActor func send(_ action: Action)
}

package com.bearmoni.afina.core.mvi

/**
 * MVI contract shared by every screen.
 *
 * The iOS app splits each screen into a `ViewStore` (`Store` protocol), a
 * `ViewState` struct and a `ViewAction` enum. The Android port keeps the very
 * same shape: [State] is immutable, [Action] describes user intents and [Effect]
 * describes one-off signals (navigation, alerts) which must not be replayed.
 */
interface MviState

interface MviAction

interface MviEffect

/** Something a store can emit to its coordinator (navigation, alert, ...). */
interface MviEvent

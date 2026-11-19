package com.bearmoni.afina.core.mvi

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope

/**
 * A `ViewModel` that owns exactly one [MviStore].
 *
 * Using the Android `ViewModel` (instead of creating the store from the
 * composable) keeps the store alive across configuration changes, but it is
 * still created and destroyed together with its screen -- the same lifetime a
 * SwiftUI `@StateObject` store has.
 */
abstract class MviViewModel<State : MviState, Action : MviAction, Effect : MviEffect, Store : MviStore<State, Action, Effect>>(
    protected val store: Store
) : ViewModel(), (Action) -> Unit {

    val state get() = store.state
    val effects get() = store.effects

    override fun invoke(action: Action) = store.send(action)

    fun send(action: Action) = store.send(action)

    override fun onCleared() {
        store.close()
        super.onCleared()
    }

    companion object {
        /** Creates a [ViewModelProvider.Factory] for a store with constructor arguments. */
        fun <VM : ViewModel> factory(builder: () -> VM): ViewModelProvider.Factory =
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <T : ViewModel> create(modelClass: Class<T>): T = builder() as T
            }
    }
}

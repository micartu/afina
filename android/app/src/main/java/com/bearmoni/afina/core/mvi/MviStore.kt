package com.bearmoni.afina.core.mvi

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * Base class for every screen store.
 *
 * * [state] is the single source of truth for rendering. It is safe to collect
 *   from a `StateFlow`, so a recomposition or a configuration change never
 *   replays an action.
 * * [effects] carries one-off events: the store is *owning* navigation, the
 *   same way the SwiftUI coordinators do. Nothing navigates from a composable.
 * * [send] is the only way to mutate state.
 *
 * The lifetime of [scope] belongs to the owner of the store (a `ViewModel` in
 * this app), so a screen keeps working across recompositions.
 */
abstract class MviStore<State : MviState, Action : MviAction, Effect : MviEffect>(
    initialState: State,
    private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
    private val reduceDispatcher: CoroutineDispatcher = Dispatchers.Main.immediate
) {

    private val _state = MutableStateFlow(initialState)
    val state: StateFlow<State> = _state.asStateFlow()

    private val _effects = MutableSharedFlow<Effect>(
        replay = 0,
        extraBufferCapacity = 32,
        onBufferOverflow = BufferOverflow.DROP_OLDEST
    )
    val effects: SharedFlow<Effect> = _effects.asSharedFlow()

    protected val currentState: State
        get() = _state.value

    /** Launches the action handling on the reducer dispatcher. */
    fun send(action: Action) {
        scope.launch(reduceDispatcher) { reduce(action) }
    }

    protected abstract suspend fun reduce(action: Action)

    /** Applies a pure state transformation. */
    protected fun setState(transform: (State) -> State) {
        _state.update(transform)
    }

    protected fun emit(effect: Effect) {
        _effects.tryEmit(effect)
    }

    protected fun launch(block: suspend CoroutineScope.() -> Unit) {
        scope.launch(block = block)
    }

    open fun close() {
        scope.cancel()
    }
}

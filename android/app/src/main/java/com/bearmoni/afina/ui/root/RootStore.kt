package com.bearmoni.afina.ui.root

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.auth.AuthService
import kotlinx.coroutines.CoroutineScope

/**
 * Port of `RootCoordinator` + `RootView`: owns the session.
 * The whole navigation of the app hangs off this single state.
 */
class RootStore(
    private val auth: AuthService,
    scope: CoroutineScope
) : MviStore<RootState, RootAction, RootEffect>(RootState(), scope) {

    init {
        // the API service reports a rejected session through this hook
        auth.sessionExpiredListener = { send(RootAction.SessionExpired) }
    }

    override suspend fun reduce(action: RootAction) {
        when (action) {
            RootAction.Appeared -> {
                val user = auth.restore()
                setState {
                    it.copy(
                        isRestoring = false,
                        user = user,
                        requiresLogin = user == null
                    )
                }
            }

            RootAction.LoggedIn -> setState {
                it.copy(user = auth.currentUser, requiresLogin = false)
            }

            RootAction.SessionExpired -> setState {
                it.copy(user = null, requiresLogin = true)
            }

            RootAction.Logout -> {
                auth.logout()
                setState { it.copy(user = null, requiresLogin = true) }
            }

            // "Not now" of the re-login sheet: the cached data stays visible
            RootAction.CancelLogin -> setState { it.copy(requiresLogin = false) }
        }
    }
}

package com.bearmoni.afina.ui.statistics

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.local.SyncPreferences
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.SyncError
import com.bearmoni.afina.data.repository.SyncService
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import java.time.Instant

/** Port of `StatisticsViewStore`. */
class StatisticsStore(
    private val cache: FinanceCache,
    private val sync: SyncService,
    private val preferences: SyncPreferences,
    scope: CoroutineScope
) : MviStore<StatisticsState, StatisticsAction, StatisticsEffect>(StatisticsState(), scope) {

    override suspend fun reduce(action: StatisticsAction) {
        when (action) {
            StatisticsAction.Appeared, StatisticsAction.Reload -> reload()

            is StatisticsAction.SyncToggled -> {
                preferences.syncEnabled = action.enabled
                setState { it.copy(syncEnabled = action.enabled, syncMessage = null) }
            }

            StatisticsAction.SyncNowTapped -> syncNow()

            // Port of `logoutTapped`: a destructive action gets a confirmation alert.
            StatisticsAction.LogoutTapped -> emit(
                StatisticsEffect.ShowAlert(
                    title = "Sign out?",
                    message = "The cached data stays on the device; you will need the password the next time."
                )
            )

            StatisticsAction.LogoutConfirmed -> emit(StatisticsEffect.Logout)

            // the alert host closes the dialog itself
            StatisticsAction.LogoutCancelled -> Unit
        }
    }

    private suspend fun reload() {
        val statistics = cache.statistics()
        setState {
            it.copy(
                statistics = statistics,
                syncEnabled = preferences.syncEnabled,
                lastSyncAt = preferences.lastSyncDate,
                isLoading = false
            )
        }
    }

    private fun syncNow() {
        if (!currentState.canSync) return
        setState { it.copy(isSyncing = true, syncMessage = null) }

        launch {
            try {
                val result = sync.sync()
                val finishedAt = Instant.now()
                preferences.lastSyncDate = finishedAt
                val statistics = cache.statistics()
                setState {
                    it.copy(
                        isSyncing = false,
                        statistics = statistics,
                        lastSyncAt = finishedAt,
                        syncMessage = result.summary
                    )
                }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Throwable) {
                setState { it.copy(isSyncing = false, syncMessage = null) }
                val message = when (error) {
                    is SyncError.Offline -> "The API service is not reachable. Your changes stay on the device."
                    is SyncError.AlreadyRunning -> "A sync is already running."
                    else -> error.message ?: "The sync failed."
                }
                emit(StatisticsEffect.ShowAlert(title = "Sync failed", message = message))
            }
        }
    }
}

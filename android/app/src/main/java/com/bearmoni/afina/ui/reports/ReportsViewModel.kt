package com.bearmoni.afina.ui.reports

import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.ui.common.Strings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class ReportsViewModel(
    cache: FinanceCache,
    strings: Strings
) : MviViewModel<ReportsState, ReportsAction, ReportsEffect, ReportsStore>(
    ReportsStore(
        cache = cache,
        strings = strings,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    )
) {
    companion object {
        fun factory(cache: FinanceCache, strings: Strings): ViewModelProvider.Factory =
            MviViewModel.factory { ReportsViewModel(cache, strings) }
    }
}

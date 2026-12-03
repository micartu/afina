package com.bearmoni.afina.ui.importing

import androidx.lifecycle.ViewModelProvider
import com.bearmoni.afina.core.mvi.MviViewModel
import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.model.ParsedStatement
import com.bearmoni.afina.data.repository.FinanceCache
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class ImportViewModel(
    cache: FinanceCache,
    statement: ParsedStatement,
    provider: ImportProvider,
    accountId: String,
) : MviViewModel<ImportState, ImportAction, ImportEffect, ImportStore>(
        ImportStore(
            cache = cache,
            statement = statement,
            provider = provider,
            accountId = accountId,
            scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
        ),
    ) {
    companion object {
        fun factory(
            cache: FinanceCache,
            statement: ParsedStatement,
            provider: ImportProvider,
            accountId: String,
        ): ViewModelProvider.Factory =
            MviViewModel.factory {
                ImportViewModel(cache, statement, provider, accountId)
            }
    }
}
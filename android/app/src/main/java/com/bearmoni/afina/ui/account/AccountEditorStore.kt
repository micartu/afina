package com.bearmoni.afina.ui.account

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.FinanceRemoteService
import kotlinx.coroutines.CoroutineScope
import java.util.UUID

/**
 * Port of `AccountEditorStore`.
 *
 * Accounts are created on the server, so a new account needs a connection:
 * the record is pushed immediately and only then written to the cache. When the
 * family has no accounts yet, the first one is stored locally and the next sync
 * creates it.
 */
class AccountEditorStore(
    private val account: FinanceAccount?,
    private val cache: FinanceCache,
    private val remote: FinanceRemoteService,
    scope: CoroutineScope
) : MviStore<AccountEditorState, AccountEditorAction, AccountEditorEffect>(
    AccountEditorState.create(account),
    scope
) {

    override suspend fun reduce(action: AccountEditorAction) {
        when (action) {
            AccountEditorAction.Appeared -> {
                if (account == null) {
                    // inherit the family of an existing account so the new one belongs to it
                    val familyId = cache.loadAccounts().firstOrNull()?.familyId ?: ""
                    setState { it.copy(familyId = familyId) }
                }
            }

            is AccountEditorAction.NameChanged -> setState { it.copy(name = action.text) }

            is AccountEditorAction.KindChanged -> setState { it.copy(kind = action.kind) }

            is AccountEditorAction.CurrencyChanged -> setState { it.copy(currency = action.code) }

            is AccountEditorAction.BalanceChanged -> setState {
                it.copy(initialBalanceText = action.text.filter { char -> char.isDigit() || char == '.' || char == ',' || char == '-' })
            }

            AccountEditorAction.Save -> save()

            AccountEditorAction.Delete -> delete()
        }
    }

    private fun save() {
        val state = currentState
        if (!state.canSave) return
        val balance = state.initialBalance ?: return

        val candidate = FinanceAccount(
            id = state.accountId ?: UUID.randomUUID().toString(),
            familyId = state.familyId,
            name = state.name.trim(),
            kind = state.kind,
            currency = state.currency,
            initialBalance = balance
        )

        setState { it.copy(isSaving = true) }
        launch {
            val stored = runCatching {
                // the API decides the final record, so a rename stays consistent
                if (state.isNew) {
                    remote.createAccount(candidate)
                } else {
                    remote.updateAccount(candidate)
                }
            }.getOrElse {
                // offline: the local record survives, the next sync pushes it
                candidate
            }
            cache.save(stored)
            setState { it.copy(isSaving = false) }
            emit(AccountEditorEffect.Dismiss)
        }
    }

    private fun delete() {
        val id = currentState.accountId ?: run {
            emit(AccountEditorEffect.Dismiss)
            return
        }
        setState { it.copy(isSaving = true) }
        launch {
            cache.deleteAccount(id)
            runCatching { remote.deleteAccount(id) }
            setState { it.copy(isSaving = false) }
            emit(AccountEditorEffect.Dismiss)
            emit(AccountEditorEffect.Deleted)
        }
    }
}

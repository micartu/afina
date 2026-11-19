package com.bearmoni.afina.ui.transaction

import com.bearmoni.afina.core.mvi.MviStore
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.data.repository.FinanceCache
import com.bearmoni.afina.data.repository.FinanceRemoteService
import com.bearmoni.afina.ui.start.TransactionEditorContext
import kotlinx.coroutines.CoroutineScope
import java.time.Instant

/**
 * Port of `TransactionEditorStore`.
 *
 * The editor always writes into the local cache first -- that is why it works
 * offline. A family member created from the editor is the only entity pushed
 * immediately, because a transaction needs its id.
 */
class TransactionEditorStore(
    private val context: TransactionEditorContext,
    private val cache: FinanceCache,
    private val remote: FinanceRemoteService,
    scope: CoroutineScope
) : MviStore<TransactionEditorState, TransactionEditorAction, TransactionEditorEffect>(
    TransactionEditorState.initial,
    scope
) {

    override suspend fun reduce(action: TransactionEditorAction) {
        when (action) {
            TransactionEditorAction.Appeared -> load()

            is TransactionEditorAction.KindChanged -> setState { state ->
                state.copy(
                    kind = action.kind,
                    // a transfer keeps magnitude but has no actor
                    actorUserId = if (action.kind == TransactionKind.TRANSFER) null else state.actorUserId
                )
            }

            is TransactionEditorAction.AmountChanged -> setState {
                it.copy(amountText = action.text.filter { char -> char.isDigit() || char == '.' || char == ',' })
            }

            is TransactionEditorAction.DetailsChanged -> setState { it.copy(details = action.text) }

            is TransactionEditorAction.DateChanged -> setState { it.copy(date = action.date) }

            is TransactionEditorAction.AccountChanged -> setState { state ->
                state.copy(
                    accountId = action.accountId,
                    // the old target may now be the source
                    targetAccountId = state.targetAccountId.takeIf { it != action.accountId }
                )
            }

            is TransactionEditorAction.TargetAccountChanged -> setState {
                it.copy(targetAccountId = action.accountId)
            }

            is TransactionEditorAction.ActorChanged -> setState { it.copy(actorUserId = action.userId) }

            TransactionEditorAction.AddUserTapped -> setState { it.copy(isAddingUser = true, newUserName = "") }

            TransactionEditorAction.CancelAddUser -> setState { it.copy(isAddingUser = false, newUserName = "") }

            is TransactionEditorAction.NewUserNameChanged -> setState { it.copy(newUserName = action.text) }

            TransactionEditorAction.ConfirmAddUser -> confirmAddUser()

            TransactionEditorAction.Save -> save()

            TransactionEditorAction.Delete -> delete()
        }
    }

    private suspend fun load() {
        val accounts = cache.loadAccounts()
        val users = cache.loadUsers()
        setState {
            TransactionEditorState.create(
                transaction = context.transaction,
                accounts = accounts,
                users = users,
                preselectedAccountId = context.preselectedAccountId
            ).copy(isSaving = false)
        }
    }

    private fun save() {
        val state = currentState
        if (!state.canSave) return
        val amount = state.signedAmount ?: return
        val accountId = state.accountId ?: return

        setState { it.copy(isSaving = true) }
        launch {
            val transaction = FinanceTransaction(
                id = state.transactionId ?: FinanceTransaction.newId(),
                accountId = accountId,
                categoryId = null,
                actorUserId = if (state.kind == TransactionKind.TRANSFER) null else state.actorUserId,
                amount = amount,
                date = state.date,
                details = state.details.trim(),
                kind = state.kind,
                targetAccountId = if (state.kind == TransactionKind.TRANSFER) state.targetAccountId else null,
                isDirty = true,
                isPendingDeletion = false,
                isServerKnown = !state.isNew
            )
            cache.save(transaction)
            emit(TransactionEditorEffect.Dismiss)
        }
    }

    private fun delete() {
        val state = currentState
        val id = state.transactionId ?: run {
            emit(TransactionEditorEffect.Dismiss)
            return
        }
        setState { it.copy(isSaving = true) }
        launch {
            cache.delete(id)
            emit(TransactionEditorEffect.Dismiss)
        }
    }

    /**
     * Creates the family member on the server and in the cache, then selects it.
     * Without a network connection the member is stored locally with a synthetic
     * email, so the operation can still be attributed.
     */
    private fun confirmAddUser() {
        val state = currentState
        if (!state.canAddUser) return
        val name = state.newUserName.trim()
        setState { it.copy(isSaving = true) }

        launch {
            val created: FinanceUser = runCatching {
                val member = remote.createMember(name)
                cache.save(member)
                member
            }.getOrElse {
                val familyId = state.accounts.firstOrNull()?.familyId ?: ""
                val member = FinanceUser(
                    id = FinanceUser.localId(),
                    familyId = familyId,
                    email = name.lowercase().replace(' ', '.') + "@local.afina",
                    displayName = name
                )
                cache.save(member)
                member
            }

            val users = cache.loadUsers()
            setState {
                it.copy(
                    users = users,
                    actorUserId = created.id,
                    isAddingUser = false,
                    newUserName = "",
                    isSaving = false
                )
            }
        }
    }
}

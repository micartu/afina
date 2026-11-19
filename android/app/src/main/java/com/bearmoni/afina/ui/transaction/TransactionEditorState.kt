package com.bearmoni.afina.ui.transaction

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.model.TransactionKind
import com.bearmoni.afina.ui.common.Amounts
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs

/** Port of `TransactionEditorState`. */
data class TransactionEditorState(
    val accounts: List<FinanceAccount> = emptyList(),
    val users: List<FinanceUser> = emptyList(),
    val transactionId: String? = null,
    val isNew: Boolean = true,
    val kind: TransactionKind = TransactionKind.EXPENSE,
    /** always the positive magnitude; the sign comes from the [kind] */
    val amountText: String = "",
    val details: String = "",
    val date: Instant = Instant.now(),
    val accountId: String? = null,
    val targetAccountId: String? = null,
    val actorUserId: String? = null,
    val isAddingUser: Boolean = false,
    val newUserName: String = "",
    val isSaving: Boolean = false
) : MviState {

    val amount: Double? get() = Amounts.parsePositive(amountText)

    val canSave: Boolean
        get() = amount != null &&
            accountId != null &&
            details.isNotBlank() &&
            !isSaving &&
            if (kind == TransactionKind.TRANSFER) {
                targetAccountId != null && targetAccountId != accountId
            } else {
                true
            }

    /** what gets stored: expenses negative, income positive, transfers as typed */
    val signedAmount: Double?
        get() = amount?.let {
            when (kind) {
                TransactionKind.EXPENSE -> -abs(it)
                TransactionKind.INCOME -> abs(it)
                TransactionKind.TRANSFER -> it
            }
        }

    val selectedAccount: FinanceAccount? get() = accounts.firstOrNull { it.id == accountId }

    val targetAccount: FinanceAccount? get() = accounts.firstOrNull { it.id == targetAccountId }

    val currencyCode: String get() = selectedAccount?.currency ?: "EUR"

    val localDate: LocalDate get() = date.atZone(ZoneId.systemDefault()).toLocalDate()

    /** the transfer targets must leave out the source account */
    val transferCandidates: List<FinanceAccount>
        get() = accounts.filter { it.id != accountId }

    val canAddUser: Boolean get() = newUserName.isNotBlank() && !isSaving

    companion object {
        val initial = TransactionEditorState()

        /** builds the state from the tapped/new record */
        fun create(
            transaction: FinanceTransaction?,
            accounts: List<FinanceAccount>,
            users: List<FinanceUser>,
            preselectedAccountId: String
        ): TransactionEditorState {
            if (transaction == null) {
                return TransactionEditorState(
                    accounts = accounts,
                    users = users,
                    isNew = true,
                    accountId = preselectedAccountId.takeIf { id -> accounts.any { it.id == id } }
                        ?: accounts.firstOrNull()?.id
                )
            }
            return TransactionEditorState(
                accounts = accounts,
                users = users,
                transactionId = transaction.id,
                isNew = false,
                kind = transaction.kind,
                amountText = Amounts.editorText(transaction.amount),
                details = transaction.details,
                date = transaction.date,
                accountId = transaction.accountId,
                targetAccountId = transaction.targetAccountId,
                actorUserId = transaction.actorUserId
            )
        }
    }
}

/** Port of `TransactionEditorAction`. */
sealed interface TransactionEditorAction : MviAction {
    data object Appeared : TransactionEditorAction
    data class KindChanged(val kind: TransactionKind) : TransactionEditorAction
    data class AmountChanged(val text: String) : TransactionEditorAction
    data class DetailsChanged(val text: String) : TransactionEditorAction
    data class DateChanged(val date: Instant) : TransactionEditorAction
    data class AccountChanged(val accountId: String) : TransactionEditorAction
    data class TargetAccountChanged(val accountId: String?) : TransactionEditorAction
    data class ActorChanged(val userId: String?) : TransactionEditorAction
    data object AddUserTapped : TransactionEditorAction
    data class NewUserNameChanged(val text: String) : TransactionEditorAction
    data object ConfirmAddUser : TransactionEditorAction
    data object CancelAddUser : TransactionEditorAction
    data object Save : TransactionEditorAction
    data object Delete : TransactionEditorAction
}

/** Port of `TransactionEditorCoordinator` dismissals. */
sealed interface TransactionEditorEffect : MviEffect {
    data object Dismiss : TransactionEditorEffect
    data class Failed(val message: String) : TransactionEditorEffect
}

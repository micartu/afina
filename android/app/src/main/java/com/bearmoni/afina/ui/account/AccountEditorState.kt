package com.bearmoni.afina.ui.account

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.ui.common.Amounts

/** the currencies of the picker (`AccountEditorState.currencies` on iOS) */
val CurrencyCodes = listOf(
    "EUR", "USD", "GBP", "CHF", "PLN", "CZK",
    "SEK", "NOK", "DKK", "UAH", "CAD", "AUD"
)

/** Port of `AccountEditorState`. */
data class AccountEditorState(
    val accountId: String? = null,
    val familyId: String = "",
    val isNew: Boolean = true,
    val name: String = "",
    val kind: AccountKind = AccountKind.CHECKING,
    val currency: String = "EUR",
    val initialBalanceText: String = "",
    val isSaving: Boolean = false
) : MviState {

    val initialBalance: Double? get() = Amounts.parseBalance(initialBalanceText)

    val canSave: Boolean
        get() = name.isNotBlank() && initialBalance != null && !isSaving

    companion object {
        val initial = AccountEditorState()

        fun create(account: FinanceAccount?): AccountEditorState {
            if (account == null) return AccountEditorState()
            return AccountEditorState(
                accountId = account.id,
                familyId = account.familyId,
                isNew = false,
                name = account.name,
                kind = account.kind,
                currency = account.currency,
                initialBalanceText = Amounts.editorText(account.initialBalance)
            )
        }
    }
}

/** Port of `AccountEditorAction`. */
sealed interface AccountEditorAction : MviAction {
    data object Appeared : AccountEditorAction
    data class NameChanged(val text: String) : AccountEditorAction
    data class KindChanged(val kind: AccountKind) : AccountEditorAction
    data class CurrencyChanged(val code: String) : AccountEditorAction
    data class BalanceChanged(val text: String) : AccountEditorAction
    data object Save : AccountEditorAction
    data object Delete : AccountEditorAction
}

/** Port of `AccountEditorCoordinator`. */
sealed interface AccountEditorEffect : MviEffect {
    data object Dismiss : AccountEditorEffect

    /** the account was removed, the detail screen has to close too */
    data object Deleted : AccountEditorEffect
}

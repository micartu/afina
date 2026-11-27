package com.bearmoni.afina.data.model

import android.content.Context
import com.bearmoni.afina.R

/**
 * Localized names of the value types.
 *
 * `TransactionKind.title` / `AccountKind.title` are the English labels that are
 * exchanged with the API service, so the name a person sees is a separate
 * lookup. Mirrors `localizedTitle` in `Afina/Common/Localization/L10n.swift`.
 */

/** the resource of the name shown for this kind */
val TransactionKind.titleRes: Int
    get() = when (this) {
        TransactionKind.INCOME -> R.string.transaction_kind_income
        TransactionKind.EXPENSE -> R.string.transaction_kind_expense
        TransactionKind.TRANSFER -> R.string.transaction_kind_transfer
    }

fun TransactionKind.localizedTitle(context: Context): String = context.getString(titleRes)

/** the resource of the name shown for this kind */
val AccountKind.titleRes: Int
    get() = when (this) {
        AccountKind.CHECKING -> R.string.account_kind_checking
        AccountKind.SAVINGS -> R.string.account_kind_savings
        AccountKind.CASH -> R.string.account_kind_cash
        AccountKind.CREDIT_CARD -> R.string.account_kind_credit_card
        AccountKind.INVESTMENT -> R.string.account_kind_investment
    }

fun AccountKind.localizedTitle(context: Context): String = context.getString(titleRes)

package com.bearmoni.afina.ui.common

import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToLong

/**
 * Number formatting shared by the rows, the totals and the editors.
 * Port of `TransactionRowView.format` and the editor `format` helpers.
 */
object Amounts {

    /** "1 234.5" -> "1 234.5", "12.0" -> "12": at most two decimals, none when whole. */
    fun format(value: Double, locale: Locale = Locale.getDefault()): String {
        val formatter = NumberFormat.getNumberInstance(locale).apply {
            maximumFractionDigits = 2
            minimumFractionDigits = if (value == value.roundToLong().toDouble()) 0 else 2
        }
        return formatter.format(value)
    }

    fun formatWithCurrency(value: Double, currency: String, locale: Locale = Locale.getDefault()): String =
        "${format(value, locale)} $currency"

    /** "+12 EUR" / "−12 EUR", the sign is the one of the flow */
    fun signed(value: Double, currency: String): String {
        val sign = if (value < 0) "−" else "+"
        return sign + format(abs(value)) + " " + currency
    }

    /**
     * Parses what the user typed. A comma works as a decimal separator and
     * anything that is not a positive number yields `null`.
     */
    fun parsePositive(text: String): Double? {
        val normalized = text.replace(',', '.').trim()
        if (normalized.isEmpty()) return null
        val value = normalized.toDoubleOrNull() ?: return null
        return if (value > 0) value else null
    }

    /** an empty balance means a new account without money yet */
    fun parseBalance(text: String): Double? {
        val normalized = text.replace(',', '.').trim()
        if (normalized.isEmpty()) return 0.0
        return normalized.toDoubleOrNull()
    }

    /** "12.5" stays "12.5", "12.0" becomes "12" -- what the editors prefill */
    fun editorText(value: Double): String {
        val magnitude = abs(value)
        return if (magnitude == magnitude.roundToLong().toDouble()) {
            magnitude.roundToLong().toString()
        } else {
            String.format(Locale.US, "%.2f", magnitude)
        }
    }
}

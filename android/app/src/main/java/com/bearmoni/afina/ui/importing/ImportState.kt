package com.bearmoni.afina.ui.importing

import com.bearmoni.afina.core.mvi.MviAction
import com.bearmoni.afina.core.mvi.MviEffect
import com.bearmoni.afina.core.mvi.MviState
import com.bearmoni.afina.data.importing.ImportCategoryChoice
import com.bearmoni.afina.data.importing.ImportProvider
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.ParsedStatementRow

/**
 * One row of the statement as the review screen shows it: what the parser read
 * and which category it is going to be filed under.
 *
 * Port of `ImportRow`.
 */
data class ImportRow(
    val id: String,
    /** the operation as read from the file */
    val parsed: ParsedStatementRow,
    /** the category the row is imported with */
    val choice: ImportCategoryChoice,
    /** every category the picker offers for this row */
    val options: List<ImportCategoryChoice>,
    /** `true` once the user picked the category of this row */
    val isOverridden: Boolean = false,
) {
    /** a row without a description still needs something to show */
    val descriptionText: String
        get() = if (parsed.description.isEmpty()) parsed.bankCategory else parsed.description
}

/** Port of `ImportState`. */
data class ImportState(
    /** the operations of the file and the categories they go to */
    val rows: List<ImportRow> = emptyList(),
    /** the account the operations are written to */
    val accountName: String = "",
    val provider: ImportProvider = ImportProvider.default,
    /** how many rows were already filed under this category by an earlier import */
    val rememberedCount: Int = 0,
    val isLoading: Boolean = true,
    val isImporting: Boolean = false,
    /** the categories the cache knows, the picker offers them */
    val categories: List<FinanceCategory> = emptyList(),
) : MviState {
    val totalIncome: Double get() = rows.filter { it.parsed.amount > 0 }.sumOf { it.parsed.amount }

    val totalExpense: Double
        get() =
            kotlin.math.abs(
                rows
                    .filter { it.parsed.amount < 0 }
                    .sumOf { it.parsed.amount },
            )

    /** how many rows the user filed by hand */
    val overriddenCount: Int get() = rows.count { it.isOverridden }

    val canImport: Boolean get() = rows.isNotEmpty() && !isImporting && !isLoading
}

/** Port of `ImportAction`. */
sealed interface ImportAction : MviAction {
    /** the review screen was shown: the categories and the remembered assignments are read */
    data object Appeared : ImportAction

    /** the user picked another category for the row with this id */
    data class CategoryChanged(
        val rowId: String,
        val choice: ImportCategoryChoice,
    ) : ImportAction

    data object ConfirmTapped : ImportAction

    data object CancelTapped : ImportAction
}

/** Port of `ImportCoordinatorEvent`. */
sealed interface ImportEffect : MviEffect {
    data object Dismiss : ImportEffect

    /** the rows were written, `count` transactions were created */
    data class Finished(
        val count: Int,
    ) : ImportEffect
}
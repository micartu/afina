package com.bearmoni.afina.data.importing

import com.bearmoni.afina.data.model.ParsedStatement
import java.io.File

/**
 * The banks the app can read a statement from.
 *
 * A provider is what the Settings picker shows and what the import flow uses
 * to turn a file into operations. Supporting another bank means adding an
 * entry here and a parser next to [SberStatementParser].
 *
 * Port of `ImportProvider.swift`.
 */
enum class ImportProvider(
    /** the value stored in the preferences and in an assignment */
    val rawValue: String,
    /** the name the picker shows; a bank name is a proper noun, so it is not translated */
    val title: String,
    /** the category every operation falls into until the user says otherwise */
    val defaultCategoryName: String,
    val defaultCategoryColor: String,
) {
    SBER(
        rawValue = "sber",
        title = "Sber",
        defaultCategoryName = "SBER",
        defaultCategoryColor = "#21A038",
    ),
    ;

    /**
     * The id of the provider category in the cache.
     *
     * A category id travels to the API service as a `Guid`, so the bucket of a
     * bank needs a real one. The sixteen bytes spell the bank name, which keeps
     * the id stable between installs and readable in a log while still being a
     * value the server can parse.
     */
    val defaultCategoryId: String get() = ImportGuid.make("afinabank" + rawValue)

    /** the MIME types the file picker offers */
    val mimeTypes: List<String> get() =
        when (this) {
            SBER -> listOf("application/pdf")
        }

    /** reads the operations of the statement at [file] */
    fun parse(file: File): ParsedStatement =
        when (this) {
            SBER -> SberStatementParser().parse(PDFLines.lines(file))
        }

    companion object {
        /** the provider of [rawValue], `null` when the value is unknown */
        fun fromRaw(rawValue: String?): ImportProvider? = entries.firstOrNull { it.rawValue == rawValue }

        /** the provider to fall back to when nothing is stored yet */
        val default: ImportProvider get() = SBER
    }
}
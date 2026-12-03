package com.bearmoni.afina.data.importing

import com.bearmoni.afina.data.model.StatementImportError
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import java.io.File

/**
 * A piece of a page: some text at a known place.
 */
data class PDFTextSegment(
    var page: Int,
    /** distance from the top of the page, PDF coordinates */
    var minY: Double,
    /** distance from the left edge of the page */
    var minX: Double,
    var text: String,
)

/**
 * Turns a PDF page into lines of text.
 *
 * `PDFTextStripper` returns one paragraph per *text run*, which splits a table
 * row into its columns and puts the columns of one row on separate lines
 * (`17.11.2026 06:58 Перевод СБП` / `+2 178 005,34 2 178 005,34`). A statement
 * is a table, so the columns of one visual line have to be joined again: the
 * segments keep the geometry, and segments of a page that share their vertical
 * position belong to the same row.
 *
 * The counterpart of `PDFLines.swift`.
 */
object PDFLines {
    /** the text of the PDF at `file`, one string per visual line, in reading order */
    fun lines(file: File): List<String> {
        val document =
            try {
                PDDocument.load(file)
            } catch (error: Exception) {
                throw StatementImportError.UnreadableFile()
            }
        return document.use { join(segments(it)) }
    }

    /** the lines of a document which is already open (used by the tests) */
    fun join(segments: List<PDFTextSegment>): List<String> {
        val lines = mutableListOf<String>()
        // segments arrive page by page, top to bottom; a row is a group of
        // segments of one page sharing their vertical position
        var currentPage = Int.MIN_VALUE
        var currentY = Double.NaN
        val buffer = mutableListOf<PDFTextSegment>()

        fun flush() {
            if (buffer.isEmpty()) return
            val text =
                buffer
                    .sortedBy { it.minX }
                    .joinToString(" ") { it.text }
                    .replace('\u00a0', ' ')
                    .split(WHITESPACE)
                    .filter { it.isNotEmpty() }
                    .joinToString(" ")
            if (text.isNotEmpty()) lines += text
            buffer.clear()
        }

        val sorted =
            segments.sortedWith(
                compareBy<PDFTextSegment> { it.page }
                    .thenByDescending { it.minY }
                    .thenBy { it.minX },
            )
        for (segment in sorted) {
            // the tolerance covers the baseline jitter of one visual row
            val sameLine =
                segment.page == currentPage && kotlin.math.abs(segment.minY - currentY) < LINE_TOLERANCE
            if (!sameLine) {
                flush()
                currentPage = segment.page
                currentY = segment.minY
            }
            buffer += segment
        }
        flush()
        return lines
    }

    /** every text segment of every page, in the order the PDF reports them */
    fun segments(document: PDDocument): List<PDFTextSegment> {
        val collector = SegmentCollector()
        // getText drives the page loop, which also sets the page height the
        // collector needs to flip the coordinates
        collector.getText(document)
        return collector.result
    }

    private val WHITESPACE = Regex("\\s+")

    /** the jitter of the baseline of one visual row, PDF points */
    private const val LINE_TOLERANCE = 3.0

    /**
     * A `PDFTextStripper` which keeps the geometry: it records the text it is
     * asked to draw together with the position of its first glyph.
     */
    private class SegmentCollector : PDFTextStripper() {
        val result = mutableListOf<PDFTextSegment>()

        private var page = 0
        private var pageHeight = 0.0

        override fun startPage(page: PDPage) {
            this.page = currentPageNo - 1
            pageHeight = page.mediaBox.height.toDouble()
            super.startPage(page)
        }

        override fun writeString(
            text: String,
            textPositions: List<TextPosition>,
        ) {
            // one call is one run of text on one baseline
            val first = textPositions.firstOrNull() ?: return
            val value = text.replace('\n', ' ').trim()
            if (value.isEmpty()) return
            // PDFBox reports the vertical position from the top of the page,
            // the rows are sorted top down, so the value is flipped back
            val y = pageHeight - first.yDirAdj.toDouble()
            result += PDFTextSegment(page, y, first.xDirAdj.toDouble(), value)
        }
    }
}
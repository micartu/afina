package com.bearmoni.afina.data.importing

import androidx.test.core.app.ApplicationProvider
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.font.PDType0Font
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File

/**
 * The repository does not always carry the reference `sber.pdf`, so the geometry
 * step is exercised on a statement which is laid out the same way: the columns
 * of one row are drawn as separate text runs at one vertical position, exactly
 * like the real file does.
 *
 * This is the check that the two steps work together — PDFBox reports the
 * columns, `PDFLines` joins them back into rows, the parser reads the rows.
 */
@RunWith(RobolectricTestRunner::class)
class SberStatementLayoutTest {
    /**
     * PDFBox keeps its glyph tables in the assets of the app, so both writing
     * and reading a Cyrillic PDF needs the resource loader of the library.
     */
    @Before
    fun loadResources() {
        PDFBoxResourceLoader.init(ApplicationProvider.getApplicationContext())
    }

    /** the statement is Cyrillic, so the font has to cover it */
    private fun cyrillicFont(document: PDDocument): PDType0Font {
        val file =
            File(System.getProperty("java.home"), "lib/fonts/NotoSansCyrillic-Regular.ttf")
                .takeIf { it.isFile }
                ?: File("/System/Library/Fonts/Supplemental/Arial Unicode.ttf")
        return PDType0Font.load(document, file)
    }

    /** draws `columns` at one baseline, the way a table row is printed */
    private fun row(
        stream: PDPageContentStream,
        font: PDType0Font,
        y: Float,
        vararg columns: Pair<Float, String>,
    ) {
        for ((x, text) in columns) {
            stream.beginText()
            stream.setFont(font, 9f)
            stream.newLineAtOffset(x, y)
            stream.showText(text)
            stream.endText()
        }
    }

    private fun statementPdf(): File {
        val file = File.createTempFile("afina-statement", ".pdf")
        PDDocument().use { document ->
            val page = PDPage()
            document.addPage(page)
            PDPageContentStream(document, page).use { stream ->
                val font = cyrillicFont(document)
                // the header, the totals and two operations of the statement
                row(stream, font, 780f, 45f to "Пополнение", 349f to "1 000,00")
                row(stream, font, 760f, 45f to "Списание", 349f to "1 000,00")
                // a spend: the amount is printed without a sign
                row(stream, font, 700f, 45f to "17.11.2026 18:23 Перевод СБП", 300f to "500,00", 400f to "500,00")
                row(stream, font, 686f, 45f to "17.11.2026 110576 Перевод в Gazprombank")
                // the matching income: `+` marks money coming in
                row(stream, font, 660f, 45f to "17.11.2026 18:24 Перевод СБП", 300f to "+500,00", 400f to "0,00")
                row(stream, font, 646f, 45f to "17.11.2026 647965 Перевод из Gazprombank")
            }
            document.save(file)
        }
        return file
    }

    @Test
    fun theColumnsOfARowAreJoinedBackIntoOneLine() {
        val lines = PDFLines.lines(statementPdf())
        assertTrue(
            "the columns were not joined into a row: $lines",
            lines.any { it.startsWith("17.11.2026 18:23 Перевод СБП") && it.endsWith("500,00 500,00") },
        )
        // the operation line and its processing line stay two separate lines
        assertTrue(lines.any { it.startsWith("17.11.2026 110576 Перевод в Gazprombank") })
    }

    @Test
    fun theRowsAndTheDeclaredTotalsAreRead() {
        val parsed = SberStatementParser().parse(PDFLines.lines(statementPdf()))

        assertEquals(2, parsed.rows.size)
        assertEquals(1_000.0, parsed.declaredIncome ?: -1.0, 0.01)
        assertEquals(1_000.0, parsed.declaredExpense ?: -1.0, 0.01)
        assertEquals(500.0, parsed.income, 0.01)
        assertEquals(500.0, parsed.expense, 0.01)

        // the spend keeps its direction, the income keeps its `+`
        assertEquals(-500.0, parsed.rows[0].amount, 0.01)
        assertEquals(500.0, parsed.rows[1].amount, 0.01)
        assertEquals("Перевод СБП", parsed.rows[0].bankCategory)
        assertEquals("110576", parsed.rows[0].authorizationCode)
        assertEquals("Перевод в Gazprombank", parsed.rows[0].description)
    }
}
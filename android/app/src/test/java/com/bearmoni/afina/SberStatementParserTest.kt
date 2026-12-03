package com.bearmoni.afina.data.importing

import com.bearmoni.afina.data.model.DeclaredTotals
import com.bearmoni.afina.data.model.StatementImportError
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * The import of a Sber statement has two steps that can be wrong without the
 * app saying so: turning the pages into lines, and reading the operations out
 * of those lines. A misread operation is money in the app the user never had,
 * so the check that matters is the one the statement itself prints at the top:
 * Пополнение and Списание have to add up to the rows that were read.
 *
 * Port of `AfinaTests/SberStatementParserTests.swift`. The fixture is the
 * reference statement `sber.pdf` of the repository root; the whole-statement
 * tests are skipped when it is not checked out.
 */
class SberStatementParserTest {
    /** Пополнение / Списание of the statement */
    private val declaredTotal = 6_307_477.05

    private val moscow: ZoneId = ZoneId.of("Europe/Moscow")

    // fixture ----------------------------------------------------------------

    private fun statementFile(): File? {
        // `android/app` -> `android` -> the repository root
        var directory: File? = File(System.getProperty("user.dir") ?: ".").absoluteFile
        repeat(4) {
            val candidate = File(directory, "sber.pdf")
            if (candidate.isFile) return candidate
            directory = directory?.parentFile
        }
        return null
    }

    private fun statement(): com.bearmoni.afina.data.model.ParsedStatement? {
        val file = statementFile() ?: return null
        val lines = PDFLines.lines(file)
        return SberStatementParser().parse(lines)
    }

    // the whole statement ----------------------------------------------------

    @Test
    fun theRowsAddUpToTheTotalsTheStatementDeclares() {
        val parsed = statement() ?: return

        assertEquals("an operation line was missed or counted twice", 126, parsed.rows.size)
        assertEquals(declaredTotal, parsed.declaredIncome ?: 0.0, 0.01)
        assertEquals(declaredTotal, parsed.declaredExpense ?: 0.0, 0.01)
        assertEquals("the income rows do not add up", declaredTotal, parsed.income, 0.01)
        assertEquals("the expense rows do not add up", declaredTotal, parsed.expense, 0.01)
        assertEquals(
            "the read rows disagree with the printed totals",
            DeclaredTotals.MATCH,
            parsed.declaredTotals,
        )
    }

    @Test
    fun theHeaderOfTheStatementIsRead() {
        val parsed = statement() ?: return

        assertEquals("sber", parsed.providerId)
        assertEquals("40817 810 1 3865 0004508", parsed.accountNumber)
        assertEquals("МИР Сберкарта •• 2744", parsed.accountLabel)
        assertEquals("Артюхов Михаил Юрьевич", parsed.ownerName)
        assertEquals("RUB", parsed.currencyCode)
        assertEquals(0.0, parsed.openingBalance ?: -1.0, 0.01)
        assertEquals(0.0, parsed.closingBalance ?: -1.0, 0.01)
        assertEquals(SberStatementParser().date("01.07.2026"), parsed.periodStart)
        assertEquals(SberStatementParser().date("01.12.2026"), parsed.periodEnd)
    }

    // single rows ------------------------------------------------------------

    /**
     * The statement prints the amount of a spend without a sign and marks money
     * coming in with `+`; a parser which drops the sign turns the whole
     * statement into a spend.
     */
    @Test
    fun anOperationKeepsTheDirectionOfItsAmount() {
        val rows = statement()?.rows ?: return

        val outgoing =
            rows.firstOrNull { it.description.startsWith("Перевод в Gazprombank") }
        assertNotNull("the outgoing transfer was not read", outgoing)
        outgoing!!
        assertEquals(-47_000.0, outgoing.amount, 0.01)
        assertEquals("Перевод СБП", outgoing.bankCategory)
        assertEquals("110576", outgoing.authorizationCode)

        // the statement prints the matching incoming operation right after it,
        // and that one carries a `+`
        val index = rows.indexOfFirst { it.id == outgoing.id }
        val incoming = rows[index + 1]
        assertEquals(47_000.0, incoming.amount, 0.01)
        assertEquals(47_000.0, incoming.balance ?: -1.0, 0.01)
        assertEquals("Перевод СБП", incoming.bankCategory)
        assertEquals("647965", incoming.authorizationCode)
        assertEquals(
            "Перевод из Gazprombank. Операция по карте ****2744",
            incoming.description,
        )
    }

    /**
     * A description which is too long for one line continues on the next one,
     * which then only carries the card mask.
     */
    @Test
    fun aDescriptionContinuesOnTheFollowingLine() {
        val rows = statement()?.rows ?: return

        val row = rows.firstOrNull { it.description.startsWith("SBERBANK ONL@IN VKLAD-KARTA") }
        assertNotNull("the continued description was not read", row)
        assertEquals(
            "SBERBANK ONL@IN VKLAD-KARTA. Операция по счету ****4508",
            row!!.description,
        )
        assertEquals("112457", row.authorizationCode)
    }

    /**
     * The amount of a row sometimes sits in a column of its own, which puts it
     * on a separate line of the extracted text but on the same visual line of
     * the page; the sum of the rows catches it when it does not.
     */
    @Test
    fun theIrregularRowIsRead() {
        val rows = statement()?.rows ?: return

        val moment = SberStatementParser().dateToken("09.07.2026 06:58", moscow)
        val sameTime = rows.filter { it.date == moment }
        assertEquals("the operations printed at 06:58 were not both read", 2, sameTime.size)

        val row = sameTime.firstOrNull { it.bankCategory == "Прочие операции" }
        assertNotNull("the irregular row was not read", row)
        assertEquals(-2_178_005.34, row!!.amount, 0.01)
        assertEquals("SBERBANK ONL@IN KARTA-VKLAD. Операция по счету ****4508", row.description)

        // the amount of the row below sits in a column of its own
        val irregular = sameTime.firstOrNull { it.bankCategory == "Перевод СБП" }
        assertNotNull("the row with its own amount column was not read", irregular)
        assertEquals(2_178_005.34, irregular!!.amount, 0.01)
        assertEquals("Газпромбанк. Операция по карте ****2744", irregular.description)
    }

    /** time and date of an operation are printed in Moscow time */
    @Test
    fun theDateOfAnOperationIsMoscowTime() {
        val rows = statement()?.rows ?: return
        val row = rows.firstOrNull { it.description.startsWith("Перевод в Gazprombank") }
        assertNotNull(row)

        val parts = ZonedDateTime.ofInstant(row!!.date, moscow)
        assertEquals(17, parts.dayOfMonth)
        assertEquals(11, parts.monthValue)
        assertEquals(2026, parts.year)
        assertEquals(18, parts.hour)
        assertEquals(23, parts.minute)
    }

    // lines ------------------------------------------------------------------

    /** a row is a group of columns sharing their vertical position, and the columns are read left to right */
    @Test
    fun columnsOfOneVisualLineAreJoined() {
        val lines =
            PDFLines.join(
                listOf(
                    PDFTextSegment(0, 500.0, 349.0, "6 307 477,05"),
                    PDFTextSegment(0, 500.0, 45.0, "Пополнение"),
                    PDFTextSegment(0, 480.0, 45.0, "Списание"),
                ),
            )

        assertEquals(listOf("Пополнение 6 307 477,05", "Списание"), lines)
    }

    @Test
    fun theSamePositionOnAnotherPageIsAnotherLine() {
        val lines =
            PDFLines.join(
                listOf(
                    PDFTextSegment(0, 500.0, 45.0, "first"),
                    PDFTextSegment(1, 500.0, 45.0, "second"),
                ),
            )

        assertEquals(listOf("first", "second"), lines)
    }

    // numbers and dates ------------------------------------------------------

    @Test
    fun aSignedAmountIsRead() {
        val parser = SberStatementParser()
        assertEquals(1_234.56, parser.amount("+1 234,56") ?: -1.0, 0.01)
        assertEquals(-1_234.56, parser.amount("1 234,56") ?: 1.0, 0.01)
        assertEquals(0.0, parser.amount("0,00") ?: -1.0, 0.01)
        assertNull(parser.amount("Перевод"))
    }

    @Test
    fun aDateIsRead() {
        val parser = SberStatementParser()
        assertEquals(parser.date("01.07.2026"), parser.date("01.07.2026"))
        assertNull(parser.date("За период"))
        assertEquals(
            listOfNotNull(parser.date("01.07.2026"), parser.date("01.12.2026")),
            parser.datesIn("За период 01.07.2026 — 01.12.2026"),
        )
    }

    // broken input -----------------------------------------------------------

    @Test
    fun aStatementWithoutOperationsIsRejected() {
        assertThrows(StatementImportError.NoOperationsFound::class.java) {
            SberStatementParser().parse(listOf("Выписка по платёжному счёту"))
        }
    }

    @Test
    fun aFileWhichIsNotAPDFIsRejected() {
        val file = File.createTempFile("afina-import", ".pdf")
        file.writeText("not a pdf")
        try {
            assertThrows(StatementImportError.UnreadableFile::class.java) {
                PDFLines.lines(file)
            }
        } finally {
            file.delete()
        }
    }
}
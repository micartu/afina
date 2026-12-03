package com.bearmoni.afina.data.importing

import com.bearmoni.afina.data.model.ParsedStatement
import com.bearmoni.afina.data.model.ParsedStatementRow
import com.bearmoni.afina.data.model.StatementImportError
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException

/**
 * Reads a Sber statement ("Выписка по платёжному счёту").
 *
 * Port of `Afina/Scene/Import/Parsing/SberStatementParser.swift`.
 *
 * The layout, in the order the pages repeat it:
 *
 * ```
 * Владелец счёта <name>                 Номер счёта 40817 810 1 3865 0004508
 * Валюта Российский рубль               Остаток на 01.07.2026 0,00
 * Пополнение 6 307 477,05               Списание 6 307 477,05
 * Расшифровка операций
 * ДАТА ОПЕРАЦИИ (МСК) | КАТЕГОРИЯ | СУММА | ОСТАТОК
 * 17.11.2026 18:23 Перевод СБП 47 000,00 0,00
 * 17.11.2026 110576 Перевод в Gazprombank. Операция по счету ****4508
 * ```
 *
 * So one operation is two lines: the operation line (date, time, the bank's
 * category, the amount and the balance) and a processing line (the
 * authorization code and the operation description). Long descriptions
 * continue on the next line, which then only carries the card mask.
 */
class SberStatementParser(
    /** the statements are printed in Moscow time */
    private val timeZone: ZoneId = MOSCOW,
) {
    // parsing ----------------------------------------------------------------

    fun parse(
        lines: List<String>,
    ): ParsedStatement {
        var statement =
            ParsedStatement(
                providerId = PROVIDER_ID,
                accountLabel = "",
            )

        var ownerPending = false
        val rows =
            mutableListOf<ParsedStatementRow>()

        for (raw in lines) {
            val line = raw.trim()
            if (line.isEmpty()) continue

            val row =
                operationLine(line, timeZone)
            if (row != null) {
                rows += row
                continue
            }

            if (rows.isNotEmpty()) {
                val processing =
                    processingLine(line)
                if (processing != null) {
                    val last = rows.last()
                    rows[rows.lastIndex] =
                        last.copy(
                            authorizationCode = processing.first,
                            description =
                                appending(
                                    processing.second,
                                    last.description,
                                ),
                        )
                    continue
                }
            }

            if (rows.isNotEmpty() &&
                line.startsWith("****")
            ) {
                val last = rows.last()
                rows[rows.lastIndex] =
                    last.copy(
                        description =
                            appending(
                                line,
                                last.description,
                            ),
                    )
                continue
            }

            // the name of the owner sits on the line below its label
            if (ownerPending) {
                statement =
                    statement.copy(
                        ownerName = line,
                    )
                ownerPending = false
                continue
            }
            if (line.startsWith(OWNER_LABEL)) {
                ownerPending = true
                continue
            }

            statement =
                readHeader(line, statement)
        }

        statement = statement.copy(rows = rows)
        if (statement.accountLabel.isEmpty()) {
            val suffix =
                statement.accountNumber
                    ?.takeLast(
                        4,
                    )
            statement =
                statement.copy(
                    accountLabel =
                        suffix?.let { "•• $it" }
                            ?: "",
                )
        }
        if (rows.isEmpty()) {
            throw StatementImportError
                .NoOperationsFound()
        }
        return statement
    }

    // header -----------------------------------------------------------------

    /**
     * A header line can carry two fields: the currency and the closing balance
     * are printed side by side, so every field is tried.
     */
    private fun readHeader(
        line: String,
        statement: ParsedStatement,
    ): ParsedStatement {
        var updated = statement

        valueOf("Номер счёта", line)?.let {
            updated =
                updated.copy(accountNumber = it)
        }
        valueOf(
            "Карты, привязанные к счёту",
            line,
        )?.let {
            updated =
                updated.copy(accountLabel = it)
        }
        valueOf("Валюта", line)?.let {
            updated =
                updated.copy(
                    currencyCode =
                        currencyCode(
                            it,
                        ),
                )
        }

        valueOf(
            "Пополнение",
            line,
        )?.let { value ->
            amount(value)?.let {
                updated =
                    updated.copy(
                        declaredIncome =
                            kotlin.math
                                .abs(
                                    it,
                                ),
                    )
            }
        }
        valueOf("Списание", line)?.let { value ->
            amount(value)?.let {
                updated =
                    updated.copy(
                        declaredExpense =
                            kotlin.math
                                .abs(
                                    it,
                                ),
                    )
            }
        }

        if (line.startsWith("Остаток на")) {
            val range =
                numberRanges(
                    line,
                ).lastOrNull()
            val balance =
                range?.let {
                    plainAmount(
                        line.substring(
                            it.first,
                            it.last + 1,
                        ),
                    )
                }
            if (balance != null) {
                // the first "Остаток на" of the document is the balance the
                // period opens with, the last one is the balance it closes with
                updated =
                    updated.copy(
                        openingBalance =
                            updated.openingBalance
                                ?: balance,
                        closingBalance = balance,
                    )
            }
        }

        if (line.startsWith("За период")) {
            val dates = datesIn(line)
            updated =
                updated.copy(
                    periodStart =
                        dates.getOrNull(
                            0,
                        ),
                    periodEnd =
                        dates.getOrNull(
                            1,
                        ),
                )
        }

        val openingIndex =
            line.indexOf(
                "Дата открытия счёта",
            )
        if (openingIndex >= 0) {
            val date =
                date(
                    line.substring(
                        openingIndex +
                            "Дата открытия счёта".length,
                    ),
                )
            updated =
                updated.copy(
                    periodStart =
                        updated.periodStart
                            ?: date,
                )
        }

        return updated
    }

    /** `Номер счёта 40817 810 1 3865 0004508` -> the part after the label */
    private fun valueOf(
        label: String,
        line: String,
    ): String? {
        val index = line.indexOf(label)
        if (index < 0) return null
        val value =
            line
                .substring(
                    index + label.length,
                ).trim()
        return value.ifEmpty { null }
    }

    private fun currencyCode(
        value: String,
    ): String {
        val lowered = value.lowercase()
        return when {
            lowered.contains("рубл") -> "RUB"

            lowered.contains("доллар") -> "USD"

            lowered.contains("евро") -> "EUR"

            lowered.contains("тенге") -> "KZT"

            // an unknown currency is kept as the statement prints it
            else -> value.ifEmpty { "RUB" }
        }
    }

    // operations -------------------------------------------------------------

    /** `17.11.2026 18:23 Перевод СБП 47 000,00 0,00` */
    private fun operationLine(
        line: String,
        zone: ZoneId,
    ): ParsedStatementRow? {
        val parts =
            line
                .split(
                    WHITESPACE,
                ).filter {
                    it.isNotEmpty()
                }
        if (parts.size <= 4) return null
        // the second column of an operation line is the time, of a processing
        // line it is the authorization code
        val time = parts[1]
        if (!time.contains(":") ||
            time.length != 5
        ) {
            return null
        }
        val date =
            dateToken(parts[0] + " " + time, zone)
                ?: return null

        val numbers = numberRanges(line)
        if (numbers.size < 2) return null
        val balanceRange =
            numbers[
                numbers.size -
                    1,
            ]
        val amountRange = numbers[numbers.size - 2]
        val sum =
            amount(
                line.substring(
                    amountRange.first,
                    amountRange.last + 1,
                ),
            )
                ?: return null
        // a balance is never printed with a sign: it is the state of the
        // account, not money moving, so it is read as a plain number
        val balance =
            plainAmount(
                line.substring(
                    balanceRange.first,
                    balanceRange.last + 1,
                ),
            )
                ?: return null

        // everything between the time and the amount is the bank's category
        val timeIndex = line.indexOf(time)
        if (timeIndex < 0) return null
        val category =
            line
                .substring(
                    timeIndex + time.length,
                    amountRange.first,
                ).trim()

        return ParsedStatementRow(
            date = date,
            bankCategory = category,
            description = "",
            amount = sum,
            balance = balance,
            authorizationCode = null,
        )
    }

    /** `17.11.2026 110576 Перевод в Gazprombank. Операция по счету ****4508` */
    private fun processingLine(
        line: String,
    ): Pair<String, String>? {
        val parts =
            line
                .split(
                    WHITESPACE,
                ).filter {
                    it.isNotEmpty()
                }
        if (parts.size < 3) return null
        if (date(parts[0]) == null) return null
        val code = parts[1]
        // an operation line has the time in the second column, a processing
        // line has the authorization code
        if (code.contains(":")) return null
        val text =
            parts
                .subList(
                    2,
                    parts.size,
                ).joinToString(" ")
        return code to text
    }

    // numbers ----------------------------------------------------------------

    /**
     * `1 234,56` / `+1 234,56` / `0,00` -> a signed number; a missing sign is
     * a spend, which is what a statement prints for money leaving the account
     */
    fun amount(text: String): Double? {
        var value =
            text
                .replace('\u00a0', ' ')
                .replace(" ", "")
                .trim()
        var sign = -1.0
        if (value.startsWith("+")) {
            sign = 1.0
            value = value.substring(1)
        } else if (value.startsWith("-")) {
            sign = -1.0
            value = value.substring(1)
        }
        if (value.isEmpty()) return null
        // a "+" is what marks money coming in, anything else is money going out
        val magnitude =
            value
                .replace(
                    ',',
                    '.',
                ).toDoubleOrNull()
                ?: return null
        // `0,00` stays zero: a balance is not a spend
        return if (magnitude ==
            0.0
        ) {
            0.0
        } else {
            sign * magnitude
        }
    }

    /** `47 000,00` -> the number it spells, sign kept when the text has one */
    fun plainAmount(text: String): Double? {
        val value =
            text
                .replace('\u00a0', ' ')
                .replace(" ", "")
                .trim()
                .replace(',', '.')
        if (value.isEmpty()) return null
        return value.toDoubleOrNull()
    }

    /**
     * the ranges of the `1 234,56` shaped numbers of a line, sign included
     *
     * Dates (`17.11.2026`) and times (`18:23`) are not money, so their digits
     * are hidden before the scan: without that the `2026` of a date runs into
     * the amount printed after it.
     */
    private fun numberRanges(
        line: String,
    ): List<IntRange> {
        val characters = line.toCharArray()
        val hidden = hiddenDigits(characters)
        val result = mutableListOf<IntRange>()
        var index = 0

        while (index < characters.size) {
            val character = characters[index]
            if (hidden[index] ||
                (
                    !character.isDigit() &&
                        character != '+' &&
                        character != '-'
                )
            ) {
                index += 1
                continue
            }

            var end = index
            // the sign belongs to the number but is not a digit
            if (characters[end] == '+' ||
                characters[end] == '-'
            ) {
                end += 1
            }
            var sawComma = false
            while (end < characters.size &&
                !hidden[end]
            ) {
                val current = characters[end]
                if (current.isDigit()) {
                    end += 1
                } else if (current == ',') {
                    sawComma = true
                    end += 1
                } else if (current == ' ' ||
                    current == '\u00a0'
                ) {
                    // a space only separates thousands inside a number
                    val next = end + 1
                    if (next >= characters.size ||
                        hidden[next] ||
                        !characters[next]
                            .isDigit() ||
                        sawComma
                    ) {
                        break
                    }
                    end = next
                } else {
                    break
                }
            }

            // only the money of a statement has a decimal part
            if (line
                    .substring(
                        index,
                        end,
                    ).contains(",")
            ) {
                result += index until end
            }
            index =
                if (end >
                    index
                ) {
                    end
                } else {
                    index + 1
                }
        }
        return result
    }

    /** which characters of a line belong to a date or a time */
    private fun hiddenDigits(
        characters: CharArray,
    ): BooleanArray {
        val hidden = BooleanArray(characters.size)
        var index = 0
        while (index < characters.size) {
            var end = index
            while (end < characters.size &&
                characters[end] != ' '
            ) {
                end += 1
            }
            val token =
                String(
                    characters,
                    index,
                    end - index,
                )
            val parts = token.split('.', ':')
            val isDate =
                parts.size == 3 &&
                    parts.map { it.length } ==
                    listOf(2, 2, 4)
            val isTime =
                parts.size == 2 &&
                    parts.map { it.length } ==
                    listOf(2, 2)
            val numeric =
                parts.all { part ->
                    part.isNotEmpty() &&
                        part.all { it.isDigit() }
                }
            if ((isDate || isTime) && numeric) {
                for (position in index until end) {
                    hidden[position] =
                        true
                }
            }
            index = end + 1
        }
        return hidden
    }

    // dates ------------------------------------------------------------------

    /** `01.07.2026` -> the date at midnight in [timeZone] */
    fun date(text: String): java.time.Instant? {
        val trimmed = text.trim()
        if (trimmed.length < 10) return null
        return parseLocalDate(
            trimmed.take(10),
        )?.atStartOfDay(timeZone)?.toInstant()
    }

    /** `17.11.2026 18:23` -> the moment in [timeZone] */
    fun dateToken(
        text: String,
        zone: ZoneId,
    ): java.time.Instant? {
        val trimmed = text.trim()
        return try {
            LocalDateTime
                .parse(
                    trimmed,
                    DATE_TIME,
                ).atZone(zone)
                .toInstant()
        } catch (error: DateTimeParseException) {
            null
        }
    }

    /** every `dd.MM.yyyy` of a line, in order */
    fun datesIn(
        line: String,
    ): List<java.time.Instant> =
        line
            .split(WHITESPACE)
            .filter { it.isNotEmpty() }
            .mapNotNull { date(it) }

    private fun parseLocalDate(
        text: String,
    ): LocalDate? =
        try {
            LocalDate.parse(text, DATE)
        } catch (error: DateTimeParseException) {
            null
        }

    // helpers ----------------------------------------------------------------

    private fun appending(
        text: String,
        description: String,
    ): String =
        if (description.isEmpty()) text else "$description $text"

    companion object {
        const val PROVIDER_ID = "sber"

        val MOSCOW: ZoneId =
            ZoneId.of(
                "Europe/Moscow",
            )

        private const val OWNER_LABEL = "Владелец счёта"

        private val DATE: DateTimeFormatter =
            DateTimeFormatter
                .ofPattern(
                    "dd.MM.uuuu",
                )
        private val DATE_TIME: DateTimeFormatter =
            DateTimeFormatter
                .ofPattern(
                    "dd.MM.uuuu HH:mm",
                )
        private val WHITESPACE = Regex("\\s+")
    }
}
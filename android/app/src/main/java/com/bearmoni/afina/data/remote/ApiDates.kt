package com.bearmoni.afina.data.remote

import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException

/**
 * The .NET service emits ISO-8601 timestamps (`2026-11-16T10:00:00Z`) with
 * fractional seconds only when the value has a non-zero sub-second part, so
 * both forms are accepted. Mirrors `ApiJSONResponseDecoder`.
 */
object ApiDates {

    private val isoWithFraction: DateTimeFormatter =
        DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSSSSSS")

    fun parse(raw: String): Instant {
        val value = raw.trim()
        // "Z" or an offset is handled by the JDK parser first
        runCatching { return OffsetDateTime.parse(value).toInstant() }
        runCatching { return Instant.parse(value) }
        // a timestamp without a zone is treated as UTC (what the API service stores)
        runCatching { return java.time.LocalDateTime.parse(value).toInstant(ZoneOffset.UTC) }
        runCatching { return java.time.LocalDate.parse(value.take(10)).atStartOfDay(ZoneOffset.UTC).toInstant() }
        throw DateTimeParseException("Expected an ISO-8601 timestamp, got $raw", raw, 0)
    }

    /** timestamps are sent with millisecond precision and a UTC marker */
    fun format(instant: Instant): String = DateTimeFormatter
        .ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSSXXX")
        .withZone(UtcZone)
        .let { it.format(instant) }

    private val UtcZone = ZoneOffset.UTC

    /** human readable "16 Nov 2026" style output used by the list rows */
    fun friendlyDate(instant: Instant): String {
        val formatter = DateTimeFormatter.ofPattern("d MMM yyyy").withZone(java.time.ZoneId.systemDefault())
        return formatter.format(instant)
    }

    /** "16.11.2026" -- compact form used by the editors */
    fun shortDate(instant: Instant): String =
        DateTimeFormatter.ofPattern("dd.MM.yyyy").withZone(java.time.ZoneId.systemDefault()).format(instant)

    fun shortDateTime(instant: Instant): String {
        val formatter = DateTimeFormatter.ofPattern("d MMM yyyy, HH:mm").withZone(java.time.ZoneId.systemDefault())
        return formatter.format(instant)
    }
}

package com.midknightltd.wherewattsgo.logic

import java.math.BigDecimal
import java.time.LocalDate
import kotlinx.serialization.json.*
import kotlin.math.abs

internal val billFields = listOf("period_start", "period_end", "kwh_billed", "total_amount",
    "fixed_charges", "reading_kind", "prev_reading", "curr_reading")

private val dateParts = Regex("""\b(\d{1,4})[./-](\d{1,2})[./-](\d{1,4})\b""")
private val months = listOf("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
private val nonPeriodDate by lazy { deviceReadPattern("nonPeriodDate") }
private val otherService by lazy { deviceReadPattern("otherService") }
private val countryCurrency = Regex("""^([+-]?)(?:CA|US|C)(?=\$)""", RegexOption.IGNORE_CASE)
private val billDecimalComma = Regex("""^([+-]?\$?[+-]?\d+),(\d{2})(?!\d|[.,]\d)""")
private val billSpaceNumber = Regex("""^[+-]?\$?[+-]?(\d{1,3}(?:[ \u00a0\u202f]\d{3})+(?:\.\d+)?)(?!\d|[.,]\d)""")

/** Prepare the value for the unit reader. The original quote still has to pass the source check. */
internal fun billNumberWords(words: String, money: Boolean, quote: String = ""): String {
    var value = words.trim()
    if (money) {
        value = countryCurrency.replaceFirst(value, "$1")
        value = billDecimalComma.replaceFirst(value, "$1.$2")
    }
    val group = billSpaceNumber.find(value)?.groupValues?.get(1) ?: return value
    if (listOf(value, quote).any { text -> spaceNumbers(text).any { it.value.trimStart('+', '-') == group } }) {
        value = value.replaceFirst(group, group.filterNot { it in " \u00a0\u202f" })
    }
    return value
}

private fun quotedDate(text: String, date: String, quote: String): Boolean {
    if (!isCalendarDate(date) || !exactQuote(text, quote)) return false
    val (year, month, day) = LocalDate.parse(date).let { Triple(it.year, it.monthValue, it.dayOfMonth) }
    return dateParts.findAll(quote).any {
        val (a, b, c) = it.destructured
        a.length == 4 && a.toInt() == year && b.toInt() == month && c.toInt() == day ||
            ((c.length == 4 && c.toInt() == year || c.length == 2 && c.toInt() == year % 100) &&
                (a.toInt() == month && b.toInt() == day || a.toInt() == day && b.toInt() == month))
    } || run {
        val name = "${months[month - 1]}[a-z]*"
        val d = "0?${day}(?:st|nd|rd|th)?"
        Regex("""\b(?:$name\s+$d|$d\s+$name)[ ,]+$year\b""", RegexOption.IGNORE_CASE).containsMatchIn(quote)
    } || datedByRange(text, quote, year, month, day)
}

// A bill often writes the year once for the whole period: "Oct 1 to Oct 31, 2026", "1 Oct - 31 Oct 2026".
private val monthWord = "(?:${months.joinToString("|")})[a-z]*\\.?"
private const val DAY = """\d{1,2}(?:st|nd|rd|th)?"""
private const val TO = """\s*(?:-|–|—|\bto\b|\bthrough\b|\bthru\b|\buntil\b)\s*"""
private const val YEAR = """(?:,\s*|\s+)"""
private val ranges = listOf(
    // The month first. The end may leave its month out: "October 1 to 31, 2026".
    "\\b($monthWord\\s+$DAY)(?:$YEAR(\\d{4}))?$TO((?:$monthWord\\s+)?$DAY)$YEAR(\\d{4})\\b",
    // The day first. The start may leave its month out: "1 to 31 October 2026".
    "\\b($DAY(?:\\s+$monthWord)?)(?:$YEAR(\\d{4}))?$TO($DAY\\s+$monthWord)$YEAR(\\d{4})\\b",
).map { Regex(it, RegexOption.IGNORE_CASE) }

/**
 * True when the source states this date as one end of a written range and the quote holds that end's own words. The
 * year comes from the range: a start after the end belongs to the year before (Dec 15 to Jan 14, 2027).
 */
private fun datedByRange(text: String, quote: String, year: Int, month: Int, day: Int): Boolean {
    fun monthOf(words: String) = months.indexOfFirst { Regex("\\b$it", RegexOption.IGNORE_CASE).containsMatchIn(words) } + 1
    fun dayOf(words: String) = Regex("""\d{1,2}""").find(words)!!.value.toInt()
    fun covered(from: Int, to: Int): Boolean {
        var at = text.indexOf(quote)
        while (at >= 0) {
            if (at <= from && at + quote.length >= to) return true
            at = text.indexOf(quote, at + 1)
        }
        return false
    }
    return ranges.any { pattern ->
        pattern.findAll(text).any { found ->
            val (first, firstYear, last, lastYear) = found.destructured
            val startMonth = monthOf(first).takeIf { it > 0 } ?: monthOf(last)
            val endMonth = monthOf(last).takeIf { it > 0 } ?: monthOf(first)
            val endYear = lastYear.toInt()
            val startYear = firstYear.toIntOrNull()
                ?: if (startMonth * 100 + dayOf(first) <= endMonth * 100 + dayOf(last)) endYear else endYear - 1
            val startAt = found.range.first
            val endAt = startAt + found.value.lastIndexOf(last, found.value.length - lastYear.length - 1)
            (startYear == year && startMonth == month && dayOf(first) == day && covered(startAt, startAt + first.length)) ||
                (endYear == year && endMonth == month && dayOf(last) == day && covered(endAt, endAt + last.length))
        }
    }
}

/** Can the bill's named range establish the year and order of this numeric date? */
internal fun billRangeHasDate(text: String, date: String): Boolean {
    if (!isCalendarDate(date)) return false
    val day = LocalDate.parse(date)
    return datedByRange(text, text, day.year, day.monthValue, day.dayOfMonth)
}

/** The source's own words for a quote that differs from them only in capital letters. */
private fun asWritten(text: String, quote: String): String {
    val at = if (quote in text) -1 else text.indexOf(quote, ignoreCase = true)
    return if (at < 0) quote else text.substring(at, at + quote.length)
}

fun toCents(value: String): Long? = runCatching {
    BigDecimal(value).movePointRight(2).longValueExact().takeIf { it in -MAX_SAFE_INTEGER..MAX_SAFE_INTEGER }
}.getOrNull()

fun checkBill(text: String, answer: JsonObject, onDevice: Boolean = false): JsonObject {
    val quotes = mutableMapOf<String, JsonPrimitive>()
    val refused = mutableListOf<JsonPrimitive>()
    val fields = buildJsonObject {
        for (field in billFields) {
            val money = field == "total_amount" || field == "fixed_charges"
            val fact = answer[field] as? JsonObject
            val quote = fact?.word("quote")?.let { asWritten(text, it) }
            val checked = if (quote != null) when (field) {
                "period_start", "period_end" -> fact.word("value")?.takeIf {
                    !(onDevice && nonPeriodDate.containsMatchIn(quote)) && quotedDate(text, it, quote)
                }?.let(::JsonPrimitive)
                "reading_kind" -> fact.word("value")?.takeIf { it in readingKinds && exactQuote(text, quote) }?.let(::JsonPrimitive)
                else -> fact.number("value")?.takeIf {
                    !(onDevice && field == "fixed_charges" && otherService.containsMatchIn(quote)) &&
                        quotesNumber(text, it, quote, money)
                }?.let { value ->
                    if (money)
                        toCents(value.toString())?.let(::JsonPrimitive)
                    else if (value >= 0) jsonNumber(value) else null
                }
            } else null
            if (fact != null) {
                if (checked == null) refused += JsonPrimitive(field) else quotes[field] = JsonPrimitive(quote!!)
            }
            put(field, checked ?: if (field == "reading_kind") JsonPrimitive("unknown") else JsonNull)
        }
    }

    // A refused read still gives every field that passed; a pair that disagrees is blank, for the person to fill.
    fun reject(reason: String, vararg blank: String) = JsonObject(failure(reason) + mapOf(
        "refused" to JsonArray(refused),
        "partial" to JsonObject(fields + blank.associateWith { JsonNull } + ("quotes" to JsonObject(quotes - blank.toSet()))),
    ))
    val start = fields.word("period_start") ?: return reject("fields")
    val end = fields.word("period_end") ?: return reject("fields")
    val kwh = fields.number("kwh_billed") ?: return reject("fields")
    if (fields["total_amount"] == JsonNull) return reject("fields")
    if (end <= start) return reject("period", "period_start", "period_end")
    val previous = fields.number("prev_reading")
    val current = fields.number("curr_reading")
    if (current != null && previous != null && current < previous) return reject("reading_order", "prev_reading", "curr_reading")
    val mismatch = current != null && previous != null && abs(current - previous - kwh) > maxOf(current, kwh) * EPSILON
    return buildJsonObject {
        put("ok", true)
        put("bill", JsonObject(fields + ("quotes" to JsonObject(quotes))))
        put("refused", JsonArray(refused))
        put("flag", if (mismatch) JsonPrimitive("bill_kwh_mismatch") else JsonNull)
    }
}
internal val readingKinds = setOf("read", "estimated", "unknown")

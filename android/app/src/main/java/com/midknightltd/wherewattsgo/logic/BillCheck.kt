package com.midknightltd.wherewattsgo.logic

import java.math.BigDecimal
import java.time.LocalDate
import kotlinx.serialization.json.*
import kotlin.math.abs

internal val billFields = listOf("period_start", "period_end", "kwh_billed", "total_amount",
    "fixed_charges", "reading_kind", "prev_reading", "curr_reading")

private val dateParts = Regex("""\b(\d{1,4})[./-](\d{1,2})[./-](\d{1,4})\b""")
private val months = listOf("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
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
    }
}

fun toCents(value: String): Long? = runCatching {
    BigDecimal(value).movePointRight(2).longValueExact().takeIf { it in -MAX_SAFE_INTEGER..MAX_SAFE_INTEGER }
}.getOrNull()

fun checkBill(text: String, answer: JsonObject): JsonObject {
    val quotes = mutableMapOf<String, JsonPrimitive>()
    val refused = mutableListOf<JsonPrimitive>()
    val fields = buildJsonObject {
        for (field in billFields) {
            val fact = answer[field] as? JsonObject
            val quote = fact?.word("quote")
            val checked = if (quote != null) when (field) {
                "period_start", "period_end" -> fact.word("value")?.takeIf { quotedDate(text, it, quote) }?.let(::JsonPrimitive)
                "reading_kind" -> fact.word("value")?.takeIf { it in readingKinds && exactQuote(text, quote) }?.let(::JsonPrimitive)
                else -> fact.number("value")?.takeIf { quotesNumber(text, it, quote) }?.let { value ->
                    if (field == "total_amount" || field == "fixed_charges")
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

    fun reject(reason: String) = JsonObject(failure(reason) + ("refused" to JsonArray(refused)))
    val start = fields.word("period_start") ?: return reject("fields")
    val end = fields.word("period_end") ?: return reject("fields")
    val kwh = fields.number("kwh_billed") ?: return reject("fields")
    if (fields["total_amount"] == JsonNull) return reject("fields")
    if (end <= start) return reject("period")
    val previous = fields.number("prev_reading")
    val current = fields.number("curr_reading")
    if (current != null && previous != null && current < previous) return reject("reading_order")
    val mismatch = current != null && previous != null && abs(current - previous - kwh) > maxOf(current, kwh) * EPSILON
    return buildJsonObject {
        put("ok", true)
        put("bill", JsonObject(fields + ("quotes" to JsonObject(quotes))))
        put("refused", JsonArray(refused))
        put("flag", if (mismatch) JsonPrimitive("bill_kwh_mismatch") else JsonNull)
    }
}
internal val readingKinds = setOf("read", "estimated", "unknown")

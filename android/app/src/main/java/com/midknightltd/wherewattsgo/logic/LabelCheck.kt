package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.math.abs

fun exactQuote(text: String, quote: String): Boolean = quote.isNotBlank() && quote in text

private val numericToken = Regex("""[+-]?(?:(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?|\.[0-9]+)""")
fun quotesNumber(text: String, value: Double, quote: String): Boolean {
    if (!value.isFinite() || !exactQuote(text, quote)) return false
    val tokens = numericToken.findAll(text).filter { it.value.replace(",", "").toDoubleOrNull() == value }.toList()
    var start = text.indexOf(quote)
    while (start >= 0) {
        if (tokens.any { it.range.first >= start && it.range.last < start + quote.length }) return true
        start = text.indexOf(quote, start + 1)
    }
    return false
}

internal val labelFields = listOf("watts", "volts", "amps", "kwh_per_year")

fun checkLabel(text: String, answer: JsonObject): JsonObject {
    val refused = mutableListOf<JsonPrimitive>()
    val facts = buildJsonObject {
        for (field in labelFields) {
            val fact = answer[field] as? JsonObject
            val value = fact?.number("value")
            val quote = fact?.word("quote")
            val inRange = value != null && when (field) {
                "watts" -> value in 0.1..20_000.0
                "kwh_per_year" -> value >= 0
                else -> value > 0
            }
            val checked = inRange && quote != null && quotesNumber(text, value, quote)
            if (fact != null && !checked) refused += JsonPrimitive(field)
            put(field, if (checked) fact else JsonNull)
        }
    }
    val watts = (facts["watts"] as? JsonObject)?.number("value")
    val volts = (facts["volts"] as? JsonObject)?.number("value")
    val amps = (facts["amps"] as? JsonObject)?.number("value")
    val maximum = if (volts != null && amps != null) volts * amps else null
    val flagged = watts != null && maximum != null &&
        (!maximum.isFinite() || abs(watts - maximum) > maximum * (0.15 + EPSILON))
    return buildJsonObject {
        put("facts", facts)
        put("refused", JsonArray(refused))
        put("flag", if (flagged) JsonPrimitive("check the label") else JsonNull)
    }
}

fun checkLabelText(answer: JsonObject, confirmed: Boolean): String? =
    answer.word("text")?.takeIf { confirmed && it.isNotBlank() }

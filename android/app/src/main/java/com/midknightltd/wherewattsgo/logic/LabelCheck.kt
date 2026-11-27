package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.math.abs

fun exactQuote(text: String, quote: String): Boolean = quote.isNotBlank() && quote in text

private val numericToken = Regex("""[+-]?(?:(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?|\.[0-9]+)""")
private val moneyToken = Regex("""(?<![\d.,])[+-]?\d+,\d{2}(?!\d|[.,]\d)|${numericToken.pattern}""")
private val decimalComma = Regex("""[+-]?\d+,\d{2}""")
private val spaceToken = Regex("""(?<![\d.,])[+-]?\d{1,3}(?:[ \u00a0\u202f]\d{3})+(?:\.\d+)?(?!\d|[.,]\d)""")
private val readingLabel = Regex(
    """(?:\p{Sc}|\b(?:total(?:[ \t]+(?:kwh|amount|due))?|amount(?:[ \t]+due)?|balance(?:[ \t]+due)?|montant|fixed[ \t]+charges|(?:previous|current)[ \t]+reading|kwh|watts|volts|amps))[ \t]*:?[ \t]*$""",
    RegexOption.IGNORE_CASE,
)
private val currencyAfter = Regex("""^[ \t\u00a0\u202f]*\p{Sc}""")
private val groupingSpaces = Regex("""[ \u00a0\u202f]""")
private val unitWord = Regex("""[\p{L}\p{M}\p{N}_]""")
private val unitGap = Regex("""[0-9]( ?)(?:[kK][wW][hH]|[hH][zZ]|[mM][aA]|[wWvVaA])""")

internal fun spaceNumbers(text: String) = spaceToken.findAll(text).filter {
    readingLabel.containsMatchIn(text.substring(0, it.range.first)) ||
        currencyAfter.containsMatchIn(text.substring(it.range.last + 1))
}.toList()

fun quotesNumber(text: String, value: Double, quote: String, money: Boolean = false): Boolean =
    numberQuote(text, value, quote, money, labelSpacing = false) != null

private fun numberQuote(text: String, value: Double, quote: String, money: Boolean, labelSpacing: Boolean): String? {
    if (!value.isFinite() || (if (labelSpacing) quote.isBlank() else !exactQuote(text, quote))) return null
    val grouped = spaceNumbers(text)
    val ordinary = (if (money) moneyToken else numericToken).findAll(text).filter { token ->
        grouped.none { token.range.first in it.range }
    }
    val tokens = (grouped.asSequence() + ordinary).filter {
        val digits = if (money && decimalComma.matches(it.value)) it.value.replace(',', '.')
            else groupingSpaces.replace(it.value, "").replace(",", "")
        digits.toDoubleOrNull() == value
    }.toList()
    fun findQuote(words: String, unitEnd: Int? = null): String? {
        var start = text.indexOf(words)
        while (start >= 0) {
            val end = start + words.length
            val endsInsideWord = unitEnd != null && unitWord.matchAt(text, start + unitEnd) != null
            if (!endsInsideWord && tokens.any { it.range.first >= start && it.range.last < end }) {
                return text.substring(start, end)
            }
            start = text.indexOf(words, start + 1)
        }
        return null
    }

    val exact = findQuote(quote)
    if (exact != null || !labelSpacing) return exact
    for (match in unitGap.findAll(quote)) {
        val gap = match.range.first + 1
        val space = match.groupValues[1]
        val replacement = if (space.isEmpty()) " " else ""
        val words = quote.substring(0, gap) + replacement + quote.substring(gap + space.length)
        val unitEnd = match.range.last + 1 - space.length + replacement.length
        val source = findQuote(words, unitEnd)
        if (source != null) return source
    }
    return null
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
            val source = if (inRange && quote != null) {
                numberQuote(text, value, quote, money = false, labelSpacing = true)
            } else null
            if (fact != null && source == null) refused += JsonPrimitive(field)
            put(field, if (fact != null && source != null) JsonObject(fact + ("quote" to JsonPrimitive(source))) else JsonNull)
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

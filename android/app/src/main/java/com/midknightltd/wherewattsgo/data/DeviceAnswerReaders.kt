package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.guard.LeftOut
import com.midknightltd.hybridkit.guard.ValueReaders
import com.midknightltd.wherewattsgo.logic.billNumberWords
import com.midknightltd.wherewattsgo.logic.billRangeHasDate
import com.midknightltd.wherewattsgo.logic.isAllDayWords
import com.midknightltd.wherewattsgo.logic.readWrittenHours
import com.midknightltd.wherewattsgo.logic.word
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

internal val deviceSalvageFeatures = setOf(F2_LABEL, F3_HOURS, F4_BILL)

private val labelUnits = mapOf(
    "/watts/value" to listOf("W", "watt", "watts"),
    "/volts/value" to listOf("V", "volt", "volts"),
    "/amps/value" to listOf("A", "amp", "amps", "ampere", "amperes"),
    "/kwh_per_year/value" to listOf("kWh", "kWh/year", "kWh/yr", "kWh per year"),
)
private val billUnits = mapOf(
    "/kwh_billed/value" to listOf("kWh", "kilowatt hour", "kilowatt hours", "kilowatt-hour", "kilowatt-hours"),
    "/prev_reading/value" to listOf("kWh"),
    "/curr_reading/value" to listOf("kWh"),
    "/total_amount/value" to listOf("$"),
    "/fixed_charges/value" to listOf("$"),
)
private val hoursUnits = listOf("h", "hr", "hrs", "hour", "hours", "h/day", "hr/day", "hrs/day", "hour/day",
    "hours/day", "hours per day")
private val hoursPath = Regex("""/items/(\d+)/hours_per_day""")
private val billDatePath = Regex("""/period_(start|end)/value""")
private val spacedDate = Regex("""(\d{1,2})\s+(\d{1,2}),?\s+(\d{4})""")
private val yearLastDate = Regex("""(\d{1,2})([/.-])(\d{1,2})\2(\d{4})""")
private val yearFirstDate = Regex("""(\d{4})([/.-])(\d{1,2})\2(\d{1,2})""")

private fun billDateValue(text: String, source: String): String? {
    val written = spacedDate.matchEntire(text.trim())?.destructured?.let { (a, b, year) -> "$a-$b-$year" }
        ?: text.trim()
    ValueReaders.date(written, source)?.let { return it }
    // A named bill period can give its year once. Test both orders against that same source rule.
    val (year, a, b) = yearLastDate.matchEntire(written)?.destructured?.let { (a, _, b, y) -> Triple(y, a, b) }
        ?: yearFirstDate.matchEntire(written)?.destructured?.let { (y, _, a, b) -> Triple(y, a, b) }
        ?: return null
    val first = a.padStart(2, '0')
    val second = b.padStart(2, '0')
    return setOf("$year-$first-$second", "$year-$second-$first").filter { billRangeHasDate(source, it) }.singleOrNull()
}

internal data class HoursSource(val line: String, val names: List<String>)

internal fun readDeviceValue(feature: String, path: String, text: String, billText: String = "",
    answer: JsonObject? = null, hoursSource: HoursSource? = null,
): JsonPrimitive? {
    // Only a written number of hours is read. A clock window ("10PM-6AM") is left for the person: working the hours
    // out would give a number the model never wrote.
    val hour = if (feature == F3_HOURS) hoursPath.matchEntire(path) else null
    if (hour != null) {
        ValueReaders.number(text, hoursUnits)?.let { return JsonPrimitive(it) }
        val source = hoursSource ?: return null
        val items = answer?.get("items") as? JsonArray ?: return null
        val index = hour.groupValues[1].toIntOrNull() ?: return null
        val name = (items.getOrNull(index) as? JsonObject)?.word("thing_name") ?: return null
        val mentioned = items.filterIsInstance<JsonObject>().mapNotNull { it.word("thing_name") }
        return readWrittenHours(text, source.line, plainName(name), (source.names + mentioned).map(::plainName))
            ?.let(::JsonPrimitive)
    }
    val field = path.substringAfter('/').substringBefore('/')
    val quote = (answer?.get(field) as? JsonObject)?.word("quote")
    if (feature == F4_BILL && billDatePath.matches(path)) {
        val source = billText.ifEmpty { quote?.let(::plainText).orEmpty() }
        return billDateValue(text, source)?.let(::JsonPrimitive)
    }
    val units = when (feature) {
        F2_LABEL -> labelUnits[path]
        F4_BILL -> billUnits[path]
        else -> null
    }
    return units?.let {
        val words = if (feature == F4_BILL) billNumberWords(text, "$" in it, quote.orEmpty()) else text
        ValueReaders.number(words, it)
    }?.let(::JsonPrimitive)
}

internal fun omittedFields(omissions: List<LeftOut>, fields: Collection<String>) =
    omissions.mapNotNull { it.path.removePrefix("/").takeIf(fields::contains) }.map(::JsonPrimitive)

internal data class OmittedHour(val name: String, val number: Int)
private val itemPath = Regex("""/items/(\d+)""")

internal fun omittedHours(omissions: List<LeftOut>, saidAllDay: JsonArray) = omissions.mapNotNull { (path, raw) ->
    val index = itemPath.matchEntire(path)?.groupValues?.get(1)?.toInt() ?: return@mapNotNull null
    val row = raw as? JsonObject
    val name = row?.word("thing_name")?.let(::plainName).orEmpty()
    val words = row?.word("hours_per_day")
    // The existing source check can read 24 hours itself when the same thing is said to run all day.
    if (words != null && isAllDayWords(words) && saidAllDay.filterIsInstance<JsonObject>().any {
            it.word("thing_name").equals(name, ignoreCase = true)
        }) return@mapNotNull null
    OmittedHour(name, index + 1)
}

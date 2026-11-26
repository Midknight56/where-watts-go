package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*

internal data class UniqueHours(val items: JsonArray, val conflicts: Set<String>, val refused: List<JsonObject>)

internal fun uniqueHours(items: JsonArray, names: List<String>): UniqueHours {
    val unique = mutableListOf<JsonObject>()
    val conflicts = mutableSetOf<String>()
    val refused = mutableListOf<JsonObject>()
    val groups = items.filterIsInstance<JsonObject>().groupBy { it.word("thing_name").orEmpty().lowercase() }
    for ((key, group) in groups) {
        val first = group.first()
        if (group.any { it.number("hours_per_day") != first.number("hours_per_day") }) {
            conflicts += key
            refused += group
        } else {
            unique += group.firstOrNull { it.word("thing_name") in names } ?: first
        }
    }
    return UniqueHours(JsonArray(unique), conflicts, refused)
}

fun matchHours(items: JsonArray, names: List<String>): JsonObject {
    val matched = mutableListOf<JsonObject>()
    val pick = mutableListOf<JsonObject>()
    val refused = mutableListOf<JsonObject>()
    for (item in items.filterIsInstance<JsonObject>()) {
        val name = item.word("thing_name") ?: continue
        val hours = item.number("hours_per_day")
        val row = JsonObject(item.filterKeys { it == "thing_name" || it == "hours_per_day" })
        when {
            hours == null || hours !in 0.0..24.0 -> refused += row
            name in names -> matched += row
            else -> pick += row
        }
    }
    return buildJsonObject {
        put("matched", JsonArray(matched))
        put("pick", JsonArray(pick))
        put("refused", JsonArray(refused))
    }
}

// Words that say a thing never stops.
private val allDayWords = Regex("""\b(?:all day(?: long)?|all the time|always on|always plugged in|a?round the clock|day and night|non[- ]?stop)\b|\b24\s*/\s*7(?![\d/])""", RegexOption.IGNORE_CASE)
internal fun isAllDayWords(words: String) = allDayWords.matches(words.trim())
// Words that say a thing runs through the night. They name no number of hours, so the person says.
private val allNightWords = Regex("""\b(?:all night(?: long)?|over ?night|through the night)\b""", RegexOption.IGNORE_CASE)
// The all day words about some days or some times only, or turned round, say nothing about every day.
private val notDaily = Regex("""\b(?:not|never|no|sometimes|some days|when|while|weekends?|weekdays?|(?:mon|tues|wednes|thurs|fri|satur|sun)days?)\b|n['’]t\b""", RegexOption.IGNORE_CASE)
private val clauseEnds = Regex("""[,;\n]|\.(?!\d)|\bbut\b""", RegexOption.IGNORE_CASE)
private val andWord = Regex("""\band\b(?!\s+night\b)""", RegexOption.IGNORE_CASE)

private fun called(name: String) =
    Regex("""(?<![\p{L}\p{N}])${Regex.escape(name)}s?(?![\p{L}\p{N}])""", RegexOption.IGNORE_CASE)

private fun JsonElement.thing() = (this as? JsonObject)?.word("thing_name")?.lowercase()

/** The things (lower case) named in a part of the line that [wanted] takes. A part that states a number is not asked. */
private fun thingsSaid(line: String, names: List<String>, items: JsonArray, wanted: (String) -> Boolean): Set<String> {
    // Longest first, so "Bedroom TV" is not also read as "TV".
    val candidates = (names + items.mapNotNull { (it as? JsonObject)?.word("thing_name") })
        .filter { it.isNotBlank() }.distinct().sortedByDescending { it.length }
    fun stated(part: String) =
        candidates.fold(allDayWords.replace(part, " ")) { rest, name -> called(name).replace(rest, " ") }.any { it.isDigit() }
    val found = mutableSetOf<String>()
    for (clause in line.split(clauseEnds)) {
        // A clause with a number, or with both day and night words, is read piece by piece.
        val mixed = stated(clause) || allDayWords.containsMatchIn(clause) && allNightWords.containsMatchIn(clause)
        for (piece in if (mixed) clause.split(andWord) else listOf(clause)) {
            if (stated(piece) || !wanted(piece)) continue
            var part = piece
            for (name in candidates) {
                if (!called(name).containsMatchIn(part)) continue
                found += name.lowercase()
                part = called(name).replace(part, " ")
            }
        }
    }
    return found
}

private fun saidAllDay(line: String, names: List<String>, items: JsonArray) =
    thingsSaid(line, names, items) { allDayWords.containsMatchIn(it) && !notDaily.containsMatchIn(it) }

/**
 * A thing the line says runs all day is 24 hours, whatever the model read for it. Only the part of the line that says
 * so counts, and a part that states a number keeps the model's reading (web allDayHours).
 */
fun allDayHours(line: String, names: List<String>, items: JsonArray): JsonArray {
    val allDay = saidAllDay(line, names, items)
    val out = items.map { item ->
        if (item.thing() in allDay) JsonObject((item as JsonObject) + ("hours_per_day" to JsonPrimitive(24))) else item
    }
    val read = out.mapNotNull { it.thing() }.toSet()
    val added = names.filter { it.lowercase() in allDay && it.lowercase() !in read }
        .map { JsonObject(mapOf("thing_name" to JsonPrimitive(it), "hours_per_day" to JsonPrimitive(24))) }
    return JsonArray(out + added)
}

/**
 * The items whose hours the model can only have guessed: the line says the thing runs all night and gives no number.
 * A thing also said to run all day keeps its 24 hours (web nightGuesses).
 */
fun nightGuesses(line: String, names: List<String>, items: JsonArray): List<JsonElement> {
    val night = thingsSaid(line, names, items) { allNightWords.containsMatchIn(it) && !allDayWords.containsMatchIn(it) }
    val allDay = saidAllDay(line, names, items)
    return items.filter { it.thing() in night && it.thing() !in allDay }
}

/** The listed things the line names that got no hours, so the screen can ask for them (web unreadThings). */
fun unreadThings(line: String, names: List<String>, items: JsonArray, conflicts: Set<String> = emptySet()): List<String> {
    val listed = names.map { it.lowercase() }.toSet()
    val read = items.mapNotNull { (it as? JsonObject)?.word("thing_name")?.lowercase() }
    var rest = line
    // Longest first, so "Bedroom TV" is not also taken for "TV".
    val unread = names.filter { it.isNotBlank() }.distinct().sortedByDescending { it.length }.filter { name ->
        val said = called(name)
        if (!said.containsMatchIn(rest)) return@filter false
        rest = said.replace(rest, " ")
        // Read under its own name, or under a longer typed name that is none of the things ("ceiling fan").
        name.lowercase() in conflicts || read.none { it == name.lowercase() || it !in listed && said.containsMatchIn(it) }
    }.toSet()
    return names.distinct().filter { it in unread }
}

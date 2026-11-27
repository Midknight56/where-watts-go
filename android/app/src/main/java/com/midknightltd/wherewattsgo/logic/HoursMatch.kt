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
    val known = names.toSet()
    val matched = mutableListOf<JsonObject>()
    val pick = mutableListOf<JsonObject>()
    val refused = mutableListOf<JsonObject>()
    for (item in items.filterIsInstance<JsonObject>()) {
        val name = item.word("thing_name") ?: continue
        val hours = item.number("hours_per_day")
        val listed = if (name in known) name else known.singleOrNull { it.lowercase() == name.lowercase() }
        val row = JsonObject(item.filterKeys { it == "thing_name" || it == "hours_per_day" })
        when {
            hours == null || hours !in 0.0..24.0 -> refused += row
            listed != null -> matched += JsonObject(row + ("thing_name" to JsonPrimitive(listed)))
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
    fun stated(part: String): Boolean {
        val words = candidates.fold(allDayWords.replace(part, " ")) { rest, name -> called(name).replace(rest, " ") }
        return words.any { it.isDigit() } || wordDurations(words).any()
    }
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

private val frequency by lazy { deviceReadPattern("frequency") }
private val duration by lazy { deviceReadPattern("duration") }
private val unused by lazy { deviceReadPattern("unused") }
private val notUnused by lazy { deviceReadPattern("notUnused") }
private val vaguePeriod by lazy { deviceReadPattern("vaguePeriod") }
private val hoursAliases by lazy {
    Shared.json("rules/device-reads.json").getValue("hoursAliases").jsonArray.map { group ->
        group.jsonArray.map { it.jsonPrimitive.content }
    }
}
private val hoursClause = Regex("""(?<!\d),|,(?!\d)|[;\n!?]|[.](?!\d)|\bbut\b""")
private val joinedNames = Regex("""\s*and\s+(?:(?:the|my|our)\s+)?""")
private val conjunction = Regex("""\band\b""")
private val hoursSpace = Regex("""\s+""")
private val acName = Regex("""\ba/c\b""")
private val nameWord = Regex("""[\p{L}\p{N}]+""")
private val nameLetter = Regex("""\p{L}""")
private val connectingWords = setOf("a", "an", "and", "of", "or", "the")
private fun hoursName(name: String) = acName.replace(name.lowercase(), "ac")

private fun hoursForms(names: List<String>): Map<String, String?> {
    val candidates = names.map(::hoursName).distinct().filter { it.isNotBlank() }
    val forms = mutableMapOf<String, String?>()
    for (name in candidates) {
        val words = nameWord.findAll(name).map { it.value }.filter { nameLetter.containsMatchIn(it) }.toList()
        val aliases = hoursAliases.filter { group -> group.any { it == name || it in words } }.flatten()
        for (form in words.filterNot { it in connectingWords } + aliases) {
            forms[form] = if (form in forms && forms[form] != name) null else name
        }
    }
    for (name in candidates) forms[name] = name
    return forms
}

/** Separate each thing's words so one appliance cannot supply evidence for another. */
private fun hoursPhrases(line: String, names: List<String>): Map<String, List<String>> {
    val phrases = mutableMapOf<String, MutableList<String>>()
    val forms = hoursForms(names)
    val candidates = forms.keys.sortedByDescending { it.length }
    if (candidates.isEmpty()) return phrases
    val mentions = Regex(candidates.joinToString("|") { called(it).pattern })
    for (clause in hoursName(line).split(hoursClause)) {
        val found = mentions.findAll(clause).toList()
        var start = 0
        val group = mutableListOf<String>()
        fun add(end: Int) {
            val words = hoursSpace.replace(mentions.replace(clause.substring(start, end), " "), " ").trim()
            for (name in group) phrases.getOrPut(name) { mutableListOf() }.add(words)
            group.clear()
        }
        for ((index, mention) in found.withIndex()) {
            if (index > 0) {
                val gapStart = found[index - 1].range.last + 1
                val gap = clause.substring(gapStart, mention.range.first)
                if (!joinedNames.matches(gap)) {
                    val and = conjunction.findAll(gap).lastOrNull()
                    add(if (and == null) mention.range.first else gapStart + and.range.first)
                    start = if (and == null) mention.range.first else gapStart + and.range.last + 1
                }
            }
            val form = if (mention.value in forms) mention.value else mention.value.dropLast(1)
            forms[form]?.let { group += it }
        }
        add(clause.length)
    }
    return phrases
}

private val writtenMinutes = Regex("""(\d+(?:[.,]\d+)?|[.,]\d+)\s*(?:minutes?|mins?)""")
private val hourCounts = listOf(
    "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
    "twenty one", "twenty two", "twenty three", "twenty four",
)
private val wordCounts = hourCounts.withIndex().associate { (index, word) -> word to index + 1 }
// Read the whole number phrase so "five" cannot match the end of "twenty five".
private val numberToken = "(?:${hourCounts.take(20).joinToString("|")}|zero|thirty|forty|fifty|sixty|seventy|" +
    "eighty|ninety|hundred|thousand|million|billion|minus|negative)"
private val wordAmount = """${numberToken}(?:(?:[\s–—-]+|\s+(?:and|to|or)\s+)${numberToken})*"""
private val wordWithUnit = """($wordAmount)\s+(hours?|hrs?|h|minutes?|mins?|m)"""
private val writtenWordDuration = Regex(wordWithUnit)
private val sourceWordDuration = Regex(
    """(?<![\p{L}\p{N}_+–—-])$wordWithUnit(?![\p{L}\p{N}_])(\s*(?:in total|total|a day|per day|daily)\b|\s*/\s*day\b)?""",
    RegexOption.IGNORE_CASE,
)
private val countSpace = Regex("""[\s-]+""")
private fun countKey(words: String) = countSpace.replace(words.lowercase(), " ")
private fun inHours(amount: Double, unit: String) = amount / if (unit.startsWith("m")) 60 else 1

private data class WordDuration(val count: String, val amount: Int, val unit: String, val daily: Boolean)

private fun wordDurations(part: String) = sourceWordDuration.findAll(part).mapNotNull { match ->
    val (words, unit, daily) = match.destructured
    val count = countKey(words)
    wordCounts[count]?.let { WordDuration(count, it, unit.lowercase(), daily.isNotEmpty()) }
}

/** Minutes and number words need the same duration for the same thing in the person's line. */
internal fun readWrittenHours(words: String, line: String, name: String, names: List<String>): Double? {
    val written = words.trim().lowercase()
    val minutes = writtenMinutes.matchEntire(written)?.groupValues?.get(1)?.replace(',', '.')?.toDoubleOrNull()
    val spelt = writtenWordDuration.matchEntire(written)
    val count = spelt?.groupValues?.get(1)?.let(::countKey)
    val amount = count?.let(wordCounts::get)
    if (minutes == null && amount == null) return null

    val parts = hoursPhrases(line, names + name)[hoursName(name)].orEmpty().filterNot { vaguePeriod.containsMatchIn(it) }
    if (minutes != null) {
        return inHours(minutes, "m").takeIf {
            parts.any { part -> duration.findAll(part).any { match ->
                val (value, unit, daily) = match.destructured
                unit.startsWith("m") && value.replace(',', '.').toDoubleOrNull() == minutes &&
                    (daily.isNotEmpty() || !frequency.containsMatchIn(part))
            } }
        }
    }
    if (amount != null && spelt != null) {
        val unit = spelt.groupValues[2]
        return inHours(amount.toDouble(), unit).takeIf {
            parts.any { part -> wordDurations(part).any { found ->
                found.count == count && found.unit == unit && (found.daily || !frequency.containsMatchIn(part))
            } }
        }
    }
    return null
}

/** Ask when the person's words do not support the device's reading. */
fun deviceHoursGuesses(line: String, names: List<String>, items: JsonArray): List<JsonObject> {
    val rows = items.filterIsInstance<JsonObject>()
    val phrases = hoursPhrases(line, names + rows.mapNotNull { it.word("thing_name") })
    return rows.filter { item ->
        val name = item.word("thing_name") ?: return@filter false
        val hours = item.number("hours_per_day") ?: return@filter false
        val parts = phrases[hoursName(name)].orEmpty()
        val precise = parts.filterNot { vaguePeriod.containsMatchIn(it) }
        if (precise.isEmpty()) return@filter true
        if (hours == 0.0) return@filter precise.none { unused.containsMatchIn(it) && !notUnused.containsMatchIn(it) }
        if (precise.size == parts.size && precise.none { frequency.containsMatchIn(it) }) return@filter false
        precise.none { part ->
            duration.findAll(part).any { match ->
                val (amount, unit, daily) = match.destructured
                (daily.isNotEmpty() || !frequency.containsMatchIn(part)) &&
                    inHours(amount.replace(',', '.').toDouble(), unit) == hours
            } || wordDurations(part).any { found ->
                (found.daily || !frequency.containsMatchIn(part)) && inHours(found.amount.toDouble(), found.unit) == hours
            }
        }
    }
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

package com.midknightltd.wherewattsgo.logic

import com.midknightltd.wherewattsgo.ui.S
import kotlinx.serialization.json.*

internal val cutSlots = listOf("SAVE_MONEY", "SAVE_KWH", "HOURS", "HOURS_NOW")
private val noteSlots = listOf("NAME", "ACCOUNT", "READINGS_TABLE", "BILL_DATE")
private val slotPattern = Regex("""\{\{([A-Z][A-Z_]*)\}\}""")
// The energy slot holds a bare number: a line that gives it no unit gets one.
private val bareEnergy = Regex("""\{\{SAVE_KWH\}\}(?!\s*(?:kWh|kilowatt))""", RegexOption.IGNORE_CASE)
private val digits = Regex("""\p{Nd}""")

private fun fillSlots(parts: List<String>, required: List<String>, values: Map<String, String?>): List<String>? {
    val found = mutableSetOf<String>()
    val filled = parts.map { part ->
        slotPattern.replace(part) { match ->
            val name = match.groupValues[1]
            val value = values[name]
            if (name !in required || value.isNullOrBlank()) match.value else {
                found += name
                value
            }
        }
    }
    return filled.takeIf { found.size == required.size && filled.none { "{{" in it || "}}" in it } }
}

fun fillCut(name: String, text: String, names: List<String>, saving: Savings, currency: String): JsonObject {
    if (digits.containsMatchIn(text)) return failure("digits")
    if (name !in names) return failure("thing")
    val values = mapOf(
        "SAVE_MONEY" to saving.cost?.let { formatWholeCost(it, currency) },
        "SAVE_KWH" to wattsNumber(saving.kwh),
        "HOURS" to wattsNumber(saving.hours),
        "HOURS_NOW" to wattsNumber(saving.hoursNow),
    )
    val filled = fillSlots(listOf(bareEnergy.replace(text) { "{{SAVE_KWH}} kWh" }), cutSlots, values) ?: return failure("slots")
    return buildJsonObject {
        put("ok", true)
        put("text", filled.single())
    }
}

fun fillNote(subject: String, body: String, values: Map<String, String>): JsonObject {
    if (digits.containsMatchIn(subject) || digits.containsMatchIn(body)) return failure("digits")
    val filled = fillSlots(listOf(subject, body), noteSlots, values) ?: return failure("slots")
    return buildJsonObject {
        put("ok", true)
        put("subject", filled[0])
        put("body", filled[1])
    }
}

/** [side]: which side wrote the request sentence, "device" or "cloud"; null for the app's own note. */
data class NoteWords(val subject: String, val body: String, val side: String? = null)
fun builtinNote(kind: String, request: String? = null) = NoteWords(S("note_subject"), when {
    request != null -> S("note_body_request").replace("{{REQUEST}}", request)
    kind == "estimated" -> S("note_body_estimated")
    else -> S("note_body_readings_differ")
})

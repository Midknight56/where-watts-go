package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

@Serializable
data class ThingRecord(
    val id: String, val use: ThingUse, val at: String,
    val source: String = "typed", val side: String = "none",
    val quotes: Map<String, String> = emptyMap(), val photoLocalId: String? = null,
    val revision: Int = 1,
) {
    internal fun payload() = buildJsonObject {
        put("id", id)
        put("name", use.name)
        put("watts", jsonNumber(use.watts))
        put("volts", jsonNumber(use.volts))
        put("amps", jsonNumber(use.amps))
        put("kwh_per_year", jsonNumber(use.yearly))
        put("hours_per_day", jsonNumber(use.hours))
        put("duty_percent", jsonNumber(use.duty))
        put("source", source)
        put("side", side)
        put("at", at)
        put("quotes", JsonObject(quotes.mapValues { JsonPrimitive(it.value) }))
    }

    companion object {
        internal fun from(o: JsonObject) = ThingRecord(o.word("id").orEmpty(), ThingUse.from(o),
            o.word("at").orEmpty(), o.word("source") ?: "typed", o.word("side") ?: "none",
            o.quotes(), o.word("photo_local_id"))
    }
}

fun Core.saveThing(
    use: ThingUse, id: String = newId(), source: String = "typed", side: String = "none",
    quotes: Map<String, String> = emptyMap(), photoLocalId: String? = null,
): Boolean {
    val cleaned = use.copy(name = use.name.trim())
    val energy = energyPerDay(cleaned)
    if (id.isBlank() || "/" in id || cleaned.name.isBlank() || energy.kwh?.isFinite() != true ||
        cleaned.hours !in 0.0..24.0 || cleaned.duty !in 1.0..100.0 ||
        cleaned.watts?.let { it !in 0.1..20_000.0 } == true ||
        listOfNotNull(cleaned.volts, cleaned.amps).any { !it.isFinite() || it <= 0 } ||
        cleaned.yearly?.let { !it.isFinite() || it < 0 } == true) return false
    return save({ workspace ->
        if (workspace.record == null) return@save null
        val old = workspace.things[id]
        val record = ThingRecord(id, cleaned, old?.at ?: now(), source, side,
            quotes.filterKeys { it in labelFields }, photoLocalId, (old?.revision ?: 0) + 1)
        if (old == null) telemetry.log("thing_add", mapOf("source" to source))
        workspace.copy(things = workspace.things + (id to record))
    }, "things/$id")
}

fun Core.saveThingHours(changes: Map<String, Double>): Boolean {
    if (changes.isEmpty() || changes.values.any { it !in 0.0..24.0 }) return false
    return save({ workspace ->
        if (!workspace.things.keys.containsAll(changes.keys)) return@save null
        val rows = changes.mapValues { (id, hours) ->
            val old = workspace.things.getValue(id)
            old.copy(use = old.use.copy(hours = hours), revision = old.revision + 1)
        }
        workspace.copy(things = workspace.things + rows)
    }, *changes.keys.map { "things/$it" }.toTypedArray())
}

fun dutyDefault(name: String): Double {
    val table = Shared.json("rules/duty.json")
    val key = if (name.equals("refrigerator", ignoreCase = true)) "fridge" else name
    return table.getValue("rows").jsonArray.filterIsInstance<JsonObject>()
        .find { it.word("thing").equals(key.trim(), ignoreCase = true) }
        ?.number("duty_percent") ?: table.getValue("default").jsonObject.number("duty_percent") ?: 100.0
}

internal fun JsonObject.quotes() = (get("quotes") as? JsonObject).orEmpty().mapNotNull { (k, v) ->
    (v as? JsonPrimitive)?.takeIf { it.isString }?.content?.let { k to it }
}.toMap()

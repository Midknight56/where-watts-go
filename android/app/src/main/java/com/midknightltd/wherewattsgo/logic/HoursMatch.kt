package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*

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

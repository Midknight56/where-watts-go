package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*

fun checkRateCards(schedule: String, cards: JsonArray): JsonArray {
    val topics = Shared.json("schemas/domain_enums.json")["\$defs"]!!.jsonObject
        .getValue("card_topic").jsonObject.getValue("enum").jsonArray
    return JsonArray(cards.filterIsInstance<JsonObject>().filter { card ->
        card["topic"] in topics && card.word("quote")?.let { exactQuote(schedule, it) } == true
    }.map { card -> JsonObject(card.filterKeys { it == "topic" || it == "quote" }) })
}

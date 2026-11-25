package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

@Serializable
data class CardRecord(
    val id: String, val topic: String, val quote: String, val sourceName: String, val revision: Int = 1,
) {
    internal fun payload() = buildJsonObject {
        put("id", id)
        put("topic", topic)
        put("quote", quote)
        put("source_name", sourceName)
    }

    companion object {
        internal fun from(o: JsonObject) = CardRecord(o.word("id").orEmpty(), o.word("topic").orEmpty(),
            o.word("quote").orEmpty(), o.word("source_name").orEmpty())
    }
}

internal fun Core.saveRateCards(checked: JsonArray, source: String, workspaceId: String, side: String? = null): Boolean {
    val rows = checked.map {
        val card = it.jsonObject
        val topic = card.getValue("topic").jsonPrimitive.content
        val quote = card.getValue("quote").jsonPrimitive.content
        val key = cardId(source, topic, quote)
        CardRecord(key, topic, quote, source)
    }.associateBy { it.id }
    if (rows.isEmpty()) return true
    return save({ workspace ->
        if (workspace.record?.id != workspaceId) null
        else workspace.copy(cards = workspace.cards + rows,
            cardSides = if (side == null) workspace.cardSides else workspace.cardSides + rows.keys.associateWith { side })
    }, *rows.keys.map { "cards/$it" }.toTypedArray())
}

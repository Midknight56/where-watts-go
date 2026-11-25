package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.text.plainAnswer
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/*
 * A model answers in Markdown ("1. **Circle**"). Each field a screen shows is made plain where the answer comes in, so
 * every screen, file and export gets the words without the marks (as the web's modelWords.ts). The person's own words,
 * and quotes checked against them or a pasted schedule, are never changed.
 */
fun plainText(s: String): String = plainAnswer(s).trim()

/** One name or title: no list dot either. */
fun plainName(s: String): String = plainText(s).removePrefix("•").trim()

/** The answer with [change] made to the text of each of [keys] it has. */
internal fun JsonObject.plainAt(vararg keys: String, change: (String) -> String = ::plainText): JsonObject =
    JsonObject(mapValues { (key, value) ->
        if (key in keys && value is JsonPrimitive && value.isString) JsonPrimitive(change(value.content)) else value
    })

/** Each object in the array, changed the same way. */
internal fun JsonArray.plainEach(change: (JsonObject) -> JsonObject): JsonArray =
    JsonArray(map { if (it is JsonObject) change(it) else it })

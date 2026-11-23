package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

@Serializable
data class ReadingRecord(
    val id: String, val at: String, val value: Double, val source: String,
    val photoLocalId: String? = null, val revision: Int = 1,
) {
    val reading: Reading get() = Reading(at, value)
    internal fun payload() = buildJsonObject {
        put("id", id)
        put("at", at)
        put("value", jsonNumber(value))
        put("source", source)
    }

    companion object {
        internal fun from(o: JsonObject) = ReadingRecord(o.word("id").orEmpty(), o.word("at").orEmpty(),
            o.number("value") ?: 0.0, o.word("source") ?: "typed", o.word("photo_local_id"))
    }
}

val Workspace.latestReading: ReadingRecord? get() = readings.values.maxByOrNull { it.at }
fun Core.saveReading(date: String, value: Double, photoLocalId: String? = null): Boolean {
    val id = newId()
    return save({ workspace ->
        if (workspace.record == null || !isCalendarDate(date)) return@save null
        val result = meterUse(Reading(date, value), workspace.latestReading?.reading)
        if (result.atom("ok")?.boolean != true) return@save null
        val reading = ReadingRecord(id, date, value, if (photoLocalId == null) "typed" else "photo", photoLocalId)
        workspace.copy(readings = workspace.readings + (id to reading))
    }, "readings/$id")
}

fun Core.keepWattsPhoto(bytes: ByteArray): String? {
    val id = newId()
    return runCatching {
        env.store.putFile("work/$id", bytes)
        id
    }.getOrNull()
}

fun Core.dropWattsPhoto(id: String?) {
    if (id != null) env.store.deleteFile("work/$id")
}

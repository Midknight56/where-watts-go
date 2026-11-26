package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*

data class Reading(val at: String, val value: Double)
data class EstimatedBill(val estimated: Boolean, val stated: Boolean, val differs: Boolean)

private val digitGroup = Regex("[0-9]+")
private val deviceDigits = Regex("[0-9]+(?:\\.[0-9]+)?")

fun meterUse(reading: Reading, last: Reading?): JsonObject {
    if (!reading.value.isFinite() || reading.value < 0) return failure("value")
    val date = reading.at.take(10)
    if (!isCalendarDate(date)) return failure("date")
    if (last != null && reading.value < last.value) return failure("lower")
    val days = last?.let { periodDays(it.at.take(10), date) ?: return failure("date") }
    val kwh = last?.let { reading.value - it.value }
    val perDay = if (kwh != null && days != null) kwh / days else null
    return buildJsonObject {
        put("ok", true)
        put("kwh", jsonNumber(kwh))
        put("per_day", jsonNumber(perDay))
        put("flag", if (perDay != null && perDay > 200) JsonPrimitive("check the reading") else JsonNull)
    }
}

fun checkMeter(
    digits: String, at: String, last: Reading?, unit: String? = null, device: Boolean = false, meterNumber: String? = null,
): JsonObject {
    val wholeDigits = if (device) digits.substringBefore('.') else digits
    if (device || unit != null) {
        val rule = Shared.json("rules/meter-photo.json")
        val units = rule.getValue("units").jsonArray.map { it.jsonPrimitive.content }
        if (unit?.trim()?.lowercase() !in units) return failure("unit")
        if (device && wholeDigits.length > rule.getValue("max_device_digits").jsonPrimitive.int) return failure("digits")
    }
    val digitsPattern = if (device) deviceDigits else digitGroup
    if (!digitsPattern.matches(digits)) return failure("digits")
    val readingDigits = wholeDigits.trimStart('0')
    if (device && meterNumber != null && digitGroup.findAll(meterNumber).any { it.value.trimStart('0') == readingDigits }) {
        return failure("digits")
    }
    val value = readingDigits.ifEmpty { "0" }.toLongOrNull()?.takeIf { it <= MAX_SAFE_INTEGER }
        ?: return failure("value")
    val result = meterUse(Reading(at, value.toDouble()), last)
    if (result.atom("ok")?.boolean != true) return result
    return JsonObject(result + ("reading" to buildJsonObject {
        put("at", at)
        put("value", value)
    }))
}

fun checkEstimatedBill(end: String, kind: String, current: Double?, reading: Reading?): EstimatedBill {
    val stated = kind == "estimated"
    val differs = current != null && reading?.at?.take(10) == end &&
        (reading.value < current - current * 0.02 || reading.value > current + current * 0.02)
    return EstimatedBill(stated || differs, stated, differs)
}

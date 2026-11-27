package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.LeftOut
import com.midknightltd.hybridkit.guard.SalvageResult
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.json.*

internal val featureSchemas = mapOf(
    F1_LABEL_TEXT to "ai/f1_label_text.schema.json",
    F2_LABEL to "ai/f2_label.schema.json",
    F3_HOURS to "ai/f3_hours.schema.json",
    F4_BILL to "ai/f4_bill.schema.json",
    F5_METER to "ai/f5_meter.schema.json",
    F6_RATES to "ai/f6_rates.schema.json",
    F7_CUTS to "ai/f7_cuts.schema.json",
    F8_NOTE to "ai/f8_note.schema.json",
)

internal const val DEVICE_METER_SCHEMA = "ai/f5_meter_device.schema.json"

data class WattsAnswer(
    val answer: JsonObject? = null,
    val side: Side? = null,
    val failure: FailureKind? = null,
    val deviceTimedOut: Boolean = false,
    val leftOut: List<LeftOut> = emptyList(),
)

internal fun decodeWattsAnswer(
    guard: SchemaGuard,
    feature: String,
    raw: String,
    side: Side,
    exampleAnswer: JsonObject? = null,
    billText: String = "",
    hoursSource: HoursSource? = null,
): WattsAnswer {
    val device = side == Side.DEVICE
    val schema = if (device && feature == F5_METER) DEVICE_METER_SCHEMA else featureSchemas.getValue(feature)
    val shaped = guard.shape(schema, raw) as? JsonObject ?: return WattsAnswer(failure = FailureKind.BAD_OUTPUT)
    if (device && shaped == exampleAnswer) return WattsAnswer(failure = FailureKind.BAD_OUTPUT)
    if (device && feature in deviceSalvageFeatures) {
        val repaired = guard.salvageDeviceAnswer(schema, shaped) { path, text ->
            readDeviceValue(feature, path, text, billText, shaped, hoursSource)
        }
        if (repaired is SalvageResult.Ok && repaired.value != exampleAnswer) {
            return WattsAnswer(repaired.value as JsonObject, side, leftOut = repaired.leftOut)
        }
    } else if (guard.check(schema, shaped).ok) {
        return WattsAnswer(shaped, side)
    }
    return WattsAnswer(failure = FailureKind.BAD_OUTPUT)
}

private fun JsonObject.withRefused(fields: List<JsonPrimitive>): JsonObject =
    if (fields.isEmpty()) this else JsonObject(this + ("refused" to JsonArray(getValue("refused").jsonArray + fields)))

private fun JsonElement?.isBlankLabelPart(): Boolean =
    this == null || this == JsonNull || (this is JsonPrimitive && isString && content.isBlank())

internal fun WattsAnswer.omittedLabelFields(): List<JsonPrimitive> = omittedFields(leftOut.filter { (_, raw) ->
    if (raw is JsonObject) !raw["value"].isBlankLabelPart() || !raw["quote"].isBlankLabelPart()
    else !raw.isBlankLabelPart()
}, labelFields)

internal fun WattsAnswer.checkedLabel(text: String): WattsAnswer =
    copy(answer = answer?.let { checkLabel(text, it).withRefused(omittedLabelFields()) })

internal fun WattsAnswer.checkedHours(line: String, names: List<String>): WattsAnswer =
    copy(answer = (answer?.get("items") as? JsonArray)?.let { items ->
        val unique = uniqueHours(items.plainEach { item -> item.plainAt("thing_name", change = ::plainName) }, names)
        val said = JsonArray(allDayHours(line, names, unique.items).filterNot { item ->
            (item as? JsonObject)?.word("thing_name")?.lowercase() in unique.conflicts
        })
        val deviceGuesses = if (side == Side.DEVICE) deviceHoursGuesses(line, names, said) else emptyList()
        val night = nightGuesses(line, names, said)
        val guessed = said.filter { it in night || it in deviceGuesses }
        val checked = matchHours(JsonArray(said.filterNot { item -> item in guessed }), names)
        val got = JsonArray(listOf("matched", "pick").flatMap { key -> checked.getValue(key).jsonArray })
        val unread = unreadThings(line, names, got, unique.conflicts).toMutableList()
        val unasked = guessed.filterNot { item -> unread.any { it.equals((item as? JsonObject)?.word("thing_name"), true) } }
        val refused = checked.getValue("refused").jsonArray + unique.refused + unasked
        val omitted = omittedHours(leftOut, allDayHours(line, names, JsonArray(emptyList())))
        if (side == Side.DEVICE) {
            val missing = omitted.map { it.name } + refused.mapNotNull { (it as? JsonObject)?.word("thing_name") }
            for (name in missing) {
                if (name.isNotBlank() && unread.none { it.equals(name, true) }) unread += name
            }
        }
        buildJsonObject {
            checked.forEach { (key, value) -> put(key, value) }
            put("refused", JsonArray(refused))
            put("unread", JsonArray(unread.map(::JsonPrimitive)))
            if (omitted.any { it.name.isEmpty() }) {
                put("unread_entries", JsonArray(omitted.filter { it.name.isEmpty() }.map { JsonPrimitive(it.number) }))
            }
        }
    })

internal fun WattsAnswer.checkedBill(text: String, photo: Boolean): WattsAnswer = copy(answer = answer?.let { raw ->
    // Photo quotes are shown for review. Pasted bill quotes must match the text as sent.
    val value = if (!photo) raw else JsonObject(raw.mapValues { (_, fact) -> (fact as? JsonObject)?.plainAt("quote") ?: fact })
    val source = if (!photo) text else value.values.filterIsInstance<JsonObject>()
        .mapNotNull { fact -> fact.word("quote") }.joinToString("\n")
    checkBill(source, value, onDevice = side == Side.DEVICE).withRefused(omittedFields(leftOut, billFields))
})

internal fun billReadNotice(checked: JsonObject?, hasFields: Boolean, hasWholeBill: Boolean, hasOmissions: Boolean): String? = when {
    checked?.word("reason") == "period" -> "bill_period_check"
    checked?.word("reason") == "reading_order" -> "bill_reading_order"
    !hasFields && !hasOmissions -> "no_model_bill"
    !hasWholeBill -> "required_fields"
    else -> checked?.word("flag") ?: "required_fields".takeIf { (checked?.get("refused") as? JsonArray).orEmpty().isNotEmpty() }
}

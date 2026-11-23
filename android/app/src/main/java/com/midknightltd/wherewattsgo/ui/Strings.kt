package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.logic.Shared
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive
import com.midknightltd.wherewattsgo.data.*

/**
 * Words on screen from the shell and app string tables.
 * Supports {name|one|many} template forms and variable expansion.
 */
object S {
    private val appStrings: JsonObject
        get() = Shared.json("tables/strings.domain.en.json")
    private val shared: JsonObject
        get() = Shared.joinedTable("tables/strings.en.json", "tables/strings.domain.en.json", "string key")

    fun nameHint(): String = pickNameHint(shared)

    fun tourCopy(card: Int, hasModel: Boolean = false, title: Boolean = false): String {
        val appKey = "app.tour.$card.${if (title) "title" else "line"}"
        if (title) return appStrings[appKey]?.jsonPrimitive?.content ?: invoke("tour.$card.title")
        if (card == 2) {
            val specific = "app.tour.2.${if (hasModel) "line_model" else "line_none"}"
            appStrings[specific]?.jsonPrimitive?.content?.let { return it }
            appStrings["app.tour.2.line"]?.jsonPrimitive?.content?.let { return it }
            return invoke(if (hasModel) "tour.2.line_model" else "tour.2.line_none")
        }
        return appStrings[appKey]?.jsonPrimitive?.content ?: invoke("tour.$card.line")
    }

    operator fun invoke(key: String, vararg args: Pair<String, Any?>): String {
        var text = fillForms(shared[key]?.jsonPrimitive?.content ?: key, args.toMap())
        for ((name, value) in args) {
            text = text.replace("{$name}", value?.toString() ?: "")
        }
        return text
    }

    private val formRegex = Regex("""\{(\w+)\|([^|{}]*)\|([^|{}]*)\}""")

    fun fillForms(text: String, args: Map<String, Any?>): String = formRegex.replace(text) { m ->
        val (name, one, many) = m.destructured
        if (!args.containsKey(name)) m.value
        else if (args[name]?.toString()?.trim()?.toDoubleOrNull() == 1.0) one else many
    }
}

internal fun pickNameHint(table: JsonObject): String =
    table["workspace_name_hint"]?.jsonPrimitive?.content?.takeIf { it.isNotEmpty() }
        ?: table["setup.name_hint"]?.jsonPrimitive?.content.orEmpty()

internal fun D(key: String, vararg args: Pair<String, Any?>): String = S(key, *args)

internal val wattsFeatureWords = mapOf(
    F1_LABEL_TEXT to "label_photo",
    F2_LABEL to "read_label",
    F3_HOURS to "read_hours",
    F4_BILL to "read_bill",
    F5_METER to "meter_snap",
    F6_RATES to "read_schedule",
    F7_CUTS to "cut_list_title",
    F8_NOTE to "note_title",
)

internal val billKindWords = mapOf(
    "read" to "reading_kind_read", "estimated" to "reading_kind_estimated", "unknown" to "reading_kind_unknown",
)
internal val thingSourceWords = mapOf("typed" to "source_typed", "label" to "source_label", "typical" to "source_typical")
internal val rateTopicWords = mapOf(
    "energy_rate" to "rates_energy_rate", "fixed_charge" to "rates_fixed_charge", "tier" to "rates_tier",
    "time_of_use" to "rates_time_of_use", "tax" to "rates_tax", "other" to "rates_other",
)
internal val wattsDynamicKeys get() = wattsFeatureWords.values + billKindWords.values + thingSourceWords.values + rateTopicWords.values

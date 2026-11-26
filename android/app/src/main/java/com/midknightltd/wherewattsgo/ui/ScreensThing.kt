package com.midknightltd.wherewattsgo.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import androidx.compose.material3.Text

@Composable
internal fun ThingScreen(core: Core, nav: NavState, route: Screen.Thing) {
    val ws by core.workspace.collectAsState()
    val thing = ws.things[route.id]
    if (thing == null || route.edit) {
        ThingEditor(core, nav, thing)
        return
    }
    val energy = energyPerDay(thing.use)
    val slice = splitBill(listOf(thing.use), ws.latestBill?.use).slices.singleOrNull()
    ScreenFrame(
        thing.use.name, onBack = { nav.back() },
        bottom = { PillButton(D("edit"), primary = true, icon = "edit", onClick = { nav.to(route.copy(edit = true)) }) },
    ) {
        // Each fact says where it came from: the label when it has a quote, else typed (as on web), with the quote under it.
        fun fact(word: String, unit: String, key: String, value: Double?): Fact? = value?.let {
            val quote = thing.quotes[key]
            val from = D(thingSourceWords.getValue(if (quote != null) thing.source else "typed"))
            Fact(D(word), D(unit, "value" to wattsNumber(it)), listOfNotNull(from, quote).joinToString("\n"))
        }
        val facts = listOfNotNull(
            fact("watts", "watts_value", "watts", thing.use.watts),
            fact("volts", "volts_value", "volts", thing.use.volts),
            fact("amps", "amps_value", "amps", thing.use.amps),
            fact("yearly_kwh", "year_value", "kwh_per_year", thing.use.yearly),
            Fact(D("hours_per_day"), D("hour_value", "hours" to wattsNumber(thing.use.hours))),
            Fact(D("duty_percent"), D("percent_value", "percent" to wattsNumber(thing.use.duty))),
            if (energy.source == "label_maximum") energy.watts?.let { Fact(D("label_maximum"), D("watts_value", "value" to wattsNumber(it))) } else null,
            energy.kwh?.let { Fact(D("bill_energy"), D("day_kwh", "kwh" to wattsNumber(it))) },
            slice?.cost?.let { Fact(D("cost_month"), formatWholeCost(it, ws.currency), big = true) },
        )
        FactCard(facts)
        if (slice?.cost != null) Text(D("estimate_notice"), style = Type.small, color = Tokens.p.secondText)
    }
}

@Composable
private fun ThingEditor(core: Core, nav: NavState, old: ThingRecord?) {
    var name by rememberSaveable(old?.id) { mutableStateOf(old?.use?.name.orEmpty()) }
    var watts by rememberSaveable(old?.id) { mutableStateOf(old?.use?.watts?.let(::fieldNumber).orEmpty()) }
    var volts by rememberSaveable(old?.id) { mutableStateOf(old?.use?.volts?.let(::fieldNumber).orEmpty()) }
    var amps by rememberSaveable(old?.id) { mutableStateOf(old?.use?.amps?.let(::fieldNumber).orEmpty()) }
    var yearly by rememberSaveable(old?.id) { mutableStateOf(old?.use?.yearly?.let(::fieldNumber).orEmpty()) }
    var hours by rememberSaveable(old?.id) { mutableStateOf(old?.use?.hours?.let(::fieldNumber).orEmpty()) }
    var duty by rememberSaveable(old?.id) { mutableStateOf(old?.use?.duty?.let(::fieldNumber).orEmpty()) }
    var text by rememberSaveable { mutableStateOf("") }
    var method by rememberSaveable { mutableStateOf("") }
    var noticeKey by remember { mutableStateOf<String?>(null) }
    var source by rememberSaveable { mutableStateOf(old?.source ?: "typed") }
    var side by rememberSaveable { mutableStateOf(old?.side ?: "none") }
    /** Which side answered the last read here (web S4): shown under the read button. */
    var readSide by rememberSaveable { mutableStateOf<String?>(null) }
    var quotes by remember { mutableStateOf(old?.quotes.orEmpty()) }
    var proposed by remember { mutableStateOf<JsonObject?>(null) }
    var photo by remember { mutableStateOf<WattsPhoto?>(null) }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val manual = remember { BringIntoViewRequester() }
    val gate by core.gate.state.collectAsState()
    val readUnavailable = gate !is GateState.Ready && if (method == "text") {
        !core.readCloudAvailable(F2_LABEL) { labelReadPrompt(text) }
    } else {
        !core.readCloudAvailable(F1_LABEL_TEXT) { wattsPrompt(F1_LABEL_TEXT) }
    }

    val take = rememberWattsCamera { captured ->
        if (captured == null) noticeKey = "label_no_model" else scope.launch {
            busy = true
            readSide = null
            try {
                val answer = core.readLabelPhoto(captured.bitmap, captured.jpeg)
                proposed = answer.answer?.takeIf { it.word("text")?.isNotBlank() == true }
                photo = if (proposed != null) captured else null
                readSide = answer.side?.name?.lowercase().takeIf { proposed != null }
                if (proposed == null) noticeKey = "label_no_model"
            } finally { busy = false }
        }
    }
    fun clearFact(field: String) {
        quotes = quotes - field
        if (quotes.isEmpty()) {
            source = "typed"
            side = "none"
        }
    }

    fun save() {
        val fields = listOf(watts, volts, amps, yearly, hours, duty)
        val values = fields.map { it.trim().toDoubleOrNull() }
        if (fields.zip(values).any { (input, number) -> input.isNotBlank() && number == null }) {
            noticeKey = "required_fields"
        } else {
            val use = ThingUse(name, values[0], values[1], values[2], values[3],
                values[4] ?: 0.0, values[5] ?: dutyDefault(name))
            val capturedId = photo?.let { core.keepWattsPhoto(it.jpeg) }
            if (core.saveThing(use, old?.id ?: core.newId(), source, side, quotes, capturedId ?: old?.photoLocalId)) {
                if (capturedId != null) core.dropWattsPhoto(old?.photoLocalId)
                nav.back()
            } else {
                core.dropWattsPhoto(capturedId)
                noticeKey = "required_fields"
            }
        }
        }
    ScreenFrame(D(if (old == null) "thing_add_title" else "thing_title"), onBack = { nav.back() },
        bottom = { PillButton(D("save"), primary = true, enabled = !busy, onClick = { save() }) }) {
        if (old == null) {
            PillButton(D("label_photo"), primary = false, enabled = !busy, onClick = take)
            PillButton(D("label_type"), primary = false, enabled = !busy, onClick = { method = "text"; readSide = null })
            PillButton(D("label_typical"), primary = false, enabled = !busy, onClick = { method = "typical"; readSide = null })
        }
        proposed?.let { extracted ->
            WattsText(D("label_text_confirm"))
            photo?.let { WattsPhotoPreview(it, D("label_photo")) }
            WattsText(extracted.word("text").orEmpty())
            PillButton(D("confirm"), primary = false, onClick = {
                text = checkLabelText(extracted, confirmed = true).orEmpty()
                method = "text"
                proposed = null
            })
        }
        if (method == "text") {
            WattsField(D("label_type"), text, { text = it })
            PillButton(D("read_label"), primary = false, enabled = text.isNotBlank() && !busy, onClick = {
                val input = text
                scope.launch {
                    busy = true
                    try {
                        val result = core.readLabel(input)
                        val facts = result.answer?.get("facts") as? JsonObject
                        if (facts == null) noticeKey = "no_model_label" else {
                            fun fact(key: String) = facts[key] as? JsonObject
                            watts = fact("watts")?.number("value")?.let(::fieldNumber).orEmpty()
                            volts = fact("volts")?.number("value")?.let(::fieldNumber).orEmpty()
                            amps = fact("amps")?.number("value")?.let(::fieldNumber).orEmpty()
                            yearly = fact("kwh_per_year")?.number("value")?.let(::fieldNumber).orEmpty()
                            quotes = facts.mapNotNull { (key, value) ->
                                (value as? JsonObject)?.word("quote")?.let { key to it }
                            }.toMap()
                            source = if (quotes.isEmpty()) "typed" else "label"
                            side = result.side?.name?.lowercase().takeIf { quotes.isNotEmpty() } ?: "none"
                            readSide = result.side?.name?.lowercase().takeIf { quotes.isNotEmpty() }
                            noticeKey = when {
                                result.answer.word("flag") != null -> "check_label"
                                (result.answer["refused"] as? JsonArray).orEmpty().isNotEmpty() -> "label_value_refused"
                                else -> null
                            }
                            core.telemetry.log("label_check", mapOf("outcome" to when (noticeKey) {
                                "check_label" -> "check"
                                "label_value_refused" -> "refused"
                                else -> "accepted"
                            }))
                        }
                    } finally { busy = false }
                }
            })
        }
        if (method == "typical") TypicalPicker { row ->
            name = row.word("name").orEmpty()
            watts = row.atom("watts")?.content.orEmpty()
            volts = ""
            amps = ""
            yearly = ""
            hours = row.atom("hours_per_day")?.content.orEmpty()
            duty = fieldNumber(dutyDefault(name))
            source = "typical"
            side = "none"
            quotes = mapOf("watts" to row.word("quote").orEmpty())
            method = ""
        }
        if (busy) WattsText(S("common.reading"))
        // What the read said goes here, by the read button, as on the web: under the whole form it was off the screen.
        val readNotice = noticeKey?.takeIf { it != "required_fields" }
        readNotice?.takeUnless { readUnavailable && it == "label_value_refused" }?.let { ErrorLine(D(it)) }
        if (readUnavailable && (old == null || method == "text"))
            ReadModelMissing(core, gate) { scope.launch { manual.bringIntoView() } }
        readSide?.let { SourceChip(it) }
        Box(Modifier.bringIntoViewRequester(manual)) {
            WattsField(D("thing_name"), name, { name = it })
        }
        WattsField(D("watts"), watts, { watts = it; clearFact("watts") }, numeric = true)
        WattsField(D("volts"), volts, { volts = it; clearFact("volts") }, numeric = true)
        WattsField(D("amps"), amps, { amps = it; clearFact("amps") }, numeric = true)
        WattsField(D("yearly_kwh"), yearly, { yearly = it; clearFact("kwh_per_year") }, numeric = true)
        WattsField(D("hours_per_day"), hours, { hours = it }, numeric = true)
        WattsField(D("duty_percent"), duty, { duty = it }, hint = D("percent_value", "percent" to wattsNumber(dutyDefault(name))), numeric = true)
        quotes.values.forEach { WattsText(it) }
        // A save that was refused says so at the end of the form, by the Save button.
        noticeKey?.takeIf { it == "required_fields" }?.let { ErrorLine(D(it)) }
    }
}

@Composable
private fun TypicalPicker(pick: (JsonObject) -> Unit) {
    val data = remember { Shared.json("rules/typical.json") }
    val sources = data["sources"]!!.jsonObject
    val main = data.word("main_source").orEmpty()
    val rows = data["rows"]!!.jsonArray.map { it.jsonObject }.sortedBy { it.word("name") }
    val context = LocalContext.current
    WattsText(D("typical_from", "source" to sources[main]?.jsonObject?.word("short_name")), bold = true)
    for (row in rows) {
        val src = sources[row.word("source")]?.jsonObject
        val name = row.word("name").orEmpty()
        PillButton(name, primary = false, onClick = { pick(row) })
        WattsText(D("watts_value", "value" to row.atom("watts")?.content))
        row.atom("hours_per_day")?.let { WattsText(D("typical_hours_day", "hours" to it.content)) }
        val min = row.atom("hours_per_month_min")
        val max = row.atom("hours_per_month_max")
        if (min != null && max != null) WattsText(D("typical_hours", "min" to min.content, "max" to max.content))
        if (row.word("source") != main) WattsText(D("typical_row_source", "source" to src?.word("short_name")))
        src?.word("url")?.let { url ->
            QuietButton(text = D("typical_source"), onClick = {
                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            })
        }
    }
}

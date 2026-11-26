package com.midknightltd.wherewattsgo.ui

import androidx.compose.material3.Slider
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*

@Composable
internal fun HoursScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    val things = ws.things.values.toList()
    val manual = remember { mutableStateMapOf<String, Double>() }
    var line by rememberSaveable { mutableStateOf("") }
    var matches by remember { mutableStateOf<JsonObject?>(null) }
    var busy by remember { mutableStateOf(false) }
    var side by remember { mutableStateOf<String?>(null) }
    var fallback by remember { mutableStateOf(false) }
    var deviceTimedOut by remember { mutableStateOf(false) }
    var dropped by remember { mutableStateOf(emptySet<Int>()) }
    val scope = rememberCoroutineScope()
    val firstSlider = remember { BringIntoViewRequester() }
    val gate by core.gate.state.collectAsState()
    val names = things.map { it.use.name }
    val readUnavailable = gate !is GateState.Ready &&
        !core.readCloudAvailable(F3_HOURS) { hoursReadPrompt(line, names) }

    fun changeHours(id: String, value: Double) { manual[id] = value }
    ScreenFrame(D("hours_title"), onBack = { nav.back() },
        bottom = if (things.isEmpty()) null else ({
            PillButton(D("save"), primary = true, enabled = manual.isNotEmpty(),
                onClick = { if (core.saveThingHours(manual.toMap())) nav.back() })
        })) {
        if (things.isEmpty()) WattsText(D("no_things"))
        else {
            WattsField(D("hours_title"), line, { line = it; matches = null; side = null }, D("hours_example"))
            PillButton(D("read_hours"), primary = true, enabled = !busy && line.isNotBlank(), onClick = {
                scope.launch {
                    busy = true
                    deviceTimedOut = false
                    try {
                        val answer = core.readHours(line, names)
                        deviceTimedOut = answer.deviceTimedOut
                        matches = answer.answer
                        // The chip only when the answer named something to take (web S6).
                        side = answer.side?.name?.lowercase().takeIf {
                            listOf("matched", "pick").any { key -> (matches?.get(key) as? JsonArray).orEmpty().isNotEmpty() }
                        }
                        dropped = emptySet()
                        fallback = matches == null
                        matches?.let { answer -> core.telemetry.log("hours_match", listOf("matched", "pick", "refused")
                            .associateWith { (answer[it] as? JsonArray).orEmpty().size }) }
                    } finally { busy = false }
                }
            })
            if (busy) WattsText(S("common.reading"))
            if (deviceTimedOut && !readUnavailable) WattsText(D("device_read_timeout"))
            if (fallback) WattsText(D("hours_typed_fallback"))
            if (readUnavailable) ReadModelMissing(core, gate) { scope.launch { firstSlider.bringIntoView() } }
            side?.let { SourceChip(it) }
            matches?.let { checked ->
                val matched = (checked["matched"] as? JsonArray).orEmpty()
                val pick = (checked["pick"] as? JsonArray).orEmpty()
                val refused = (checked["refused"] as? JsonArray).orEmpty()
                (matched + pick).forEachIndexed { index, entry ->
                    val row = entry.jsonObject
                    val name = row.word("thing_name").orEmpty()
                    val hours = row.number("hours_per_day")
                    if (hours == null || index in dropped) return@forEachIndexed
                    val exact = things.singleOrNull { it.use.name == name }
                    if (exact != null) {
                        WattsText(name, bold = true)
                        PillButton(exact.use.name + " " + D("hour_value", "hours" to wattsNumber(hours)), primary = false,
                            onClick = { changeHours(exact.id, hours) })
                    } else {
                        // A typed name that is none of the things (or fits two): the user says which one. A button never
                        // carries the hours, so it cannot read as the app's own choice.
                        WattsText(D("hours_pick_head", "thing" to name, "hours" to wattsNumber(hours)), bold = true)
                        WattsText(D("hours_pick_ask"))
                        for (item in things) PillButton(item.use.name, primary = false,
                            onClick = { changeHours(item.id, hours); dropped = dropped + index })
                        PillButton(D("hours_pick_none"), primary = false, onClick = { dropped = dropped + index })
                    }
                }
                // A thing the line names with no hours is shown and asked for, until its slider is moved.
                (checked["unread"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.content }
                    .filterNot { name -> things.any { it.use.name == name && it.id in manual } }
                    .forEach { name ->
                        WattsText(name, bold = true)
                        WattsText(D(if (readUnavailable) "hours_typed_fallback" else "hours_missing"))
                    }
                (checked["unread_entries"] as? JsonArray).orEmpty().forEach { entry ->
                    WattsText("#${entry.jsonPrimitive.content}", bold = true)
                    WattsText(D("hours_missing"))
                }
                if (refused.isNotEmpty()) WattsText(D("hours_typed_fallback"))
            }
            for ((index, thing) in things.withIndex()) {
                val hours = manual[thing.id] ?: thing.use.hours
                WattsText(thing.use.name, bold = true)
                WattsText(D("hour_value", "hours" to wattsNumber(hours)))
                Slider(value = hours.toFloat(), onValueChange = { changeHours(thing.id, it.toDouble()) }, valueRange = 0f..24f,
                    modifier = if (index == 0) Modifier.bringIntoViewRequester(firstSlider) else Modifier)
            }
        }
    }
}

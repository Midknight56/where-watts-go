package com.midknightltd.wherewattsgo.ui

import androidx.compose.material3.Slider
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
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
    var fallback by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun changeHours(id: String, value: Double) { manual[id] = value }
    ScreenFrame(D("hours_title"), onBack = { nav.back() },
        bottom = if (things.isEmpty()) null else ({
            ActionButton(D("save"), primary = true, enabled = manual.isNotEmpty(),
                onClick = { if (core.saveThingHours(manual.toMap())) nav.back() })
        })) {
        if (things.isEmpty()) WattsText(D("no_things"))
        else {
            WattsField(D("hours_title"), line, { line = it; matches = null }, D("hours_example"))
            ActionButton(D("read_hours"), primary = true, enabled = !busy && line.isNotBlank(), onClick = {
                scope.launch {
                    busy = true
                    try {
                        matches = core.readHours(line, things.map { it.use.name }).answer
                        fallback = matches == null
                        matches?.let { answer -> core.telemetry.log("hours_match", listOf("matched", "pick", "refused")
                            .associateWith { (answer[it] as? JsonArray).orEmpty().size }) }
                    } finally { busy = false }
                }
            })
            if (busy) WattsText(S("common.reading"))
            if (fallback) WattsText(D("hours_typed_fallback"))
            matches?.let { checked ->
                val matched = (checked["matched"] as? JsonArray).orEmpty()
                val pick = (checked["pick"] as? JsonArray).orEmpty()
                val refused = (checked["refused"] as? JsonArray).orEmpty()
                for (entry in matched + pick) {
                    val row = entry.jsonObject
                    val name = row.word("thing_name")
                    val hours = row.number("hours_per_day") ?: continue
                    val exact = things.filter { it.use.name == name }.takeIf { it.size == 1 }
                    WattsText(name.orEmpty(), bold = true)
                    if (exact == null) WattsText(D("hours_pick"))
                    for (item in exact ?: things) {
                        val words = D("hour_value", "hours" to wattsNumber(hours))
                        ActionButton(item.use.name + " " + words, primary = false,
                            onClick = { changeHours(item.id, hours) })
                    }
                }
                if (refused.isNotEmpty()) WattsText(D("hours_typed_fallback"))
            }
            for (thing in things) {
                val hours = manual[thing.id] ?: thing.use.hours
                WattsText(thing.use.name, bold = true)
                WattsText(D("hour_value", "hours" to wattsNumber(hours)))
                Slider(value = hours.toFloat(), onValueChange = { changeHours(thing.id, it.toDouble()) }, valueRange = 0f..24f)
            }
        }
    }
}

package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*

@Composable
internal fun MeterScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    val gate by core.gate.state.collectAsState()
    val readUnavailable = gate !is GateState.Ready &&
        !core.readCloudAvailable(F5_METER) { wattsPrompt(F5_METER) }
    var date by rememberSaveable { mutableStateOf(core.today()) }
    var value by rememberSaveable { mutableStateOf("") }
    var form by rememberSaveable { mutableStateOf(false) }
    var status by remember { mutableStateOf<String?>(null) }
    var photo by remember { mutableStateOf<WattsPhoto?>(null) }
    var busy by remember { mutableStateOf(false) }
    var side by remember { mutableStateOf<String?>(null) }
    var approvedFlag by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val take = rememberWattsCamera { captured ->
        form = true
        if (captured == null) status = "meter_type" else scope.launch {
            busy = true
            side = null
            if (photo != null) {
                value = ""
                photo = null
            }
            try {
                val answer = core.readMeter(captured.bitmap, captured.jpeg, date)
                val checked = answer.answer
                val reading = checked?.get("reading") as? JsonObject
                if (reading != null) {
                    value = reading.atom("value")?.content.orEmpty()
                    photo = captured
                    side = answer.side?.name?.lowercase()
                    status = "verify_photo"
                } else status = if (checked?.word("reason") == "lower") "meter_lower" else "meter_type"
                approvedFlag = false
            } finally { busy = false }
        }
    }
    fun saveReading() {
        val typed = value.toDoubleOrNull()
        val result = typed?.let { meterUse(Reading(date, it), ws.latestReading?.reading) }
        val source = if (photo == null) "typed" else "photo"
        if (result?.atom("ok")?.booleanOrNull != true) {
            status = if (result?.word("reason") == "lower") "meter_lower" else "required_fields"
            core.telemetry.log("meter_add", mapOf("source" to source, "outcome" to "refused"))
        } else if (result.word("flag") != null && !approvedFlag) {
            status = "check_reading"
            approvedFlag = true
        } else {
            val id = photo?.let { core.keepWattsPhoto(it.jpeg) }
            if (core.saveReading(date, typed, id)) {
                core.telemetry.log("meter_add", mapOf("source" to source,
                    "outcome" to if (result.word("flag") == null) "accepted" else "check"))
                value = ""
                status = null
                photo = null
                form = false
                approvedFlag = false
            } else {
                core.dropWattsPhoto(id)
                status = "required_fields"
            }
        }
            }
    ScreenFrame(D("meter_title"),
        bottom = if (form && !busy) ({
            PillButton(D(if (approvedFlag) "confirm" else "save"), primary = true, onClick = { saveReading() })
        }) else null) {
        PillButton(D("meter_snap"), primary = false, enabled = !busy, onClick = take)
        PillButton(D("meter_type"), primary = false, enabled = !busy, onClick = { form = true; side = null })
        if (readUnavailable) ReadModelMissing(core, gate) { form = true; side = null }
        if (busy) WattsText(S("common.reading"))
        if (ws.readings.isEmpty()) WattsText(D("meter_first"))
        if (form && !busy) {
            photo?.let { WattsPhotoPreview(it, D("meter_snap")) }
            WattsField(D("meter_date"), date, { date = it; approvedFlag = false }, D("date_hint"))
            WattsField(D("meter_value"), value, { value = it; photo = null; approvedFlag = false; side = null }, numeric = true)
            status?.let { WattsText(D(it)) }
        }
        side?.let { SourceChip(it) }
        val rows = ws.readings.values.sortedByDescending { it.at }
        if (rows.size > 1) {
            val usage = meterUse(rows[0].reading, rows[1].reading)
            usage.number("kwh")?.let {
                SectionTitle(D("meter_use"))
                WattsText(D("energy_kwh", "kwh" to wattsNumber(it)))
            }
            usage.number("per_day")?.let { WattsText(D("day_kwh", "kwh" to wattsNumber(it))) }
        }
        for (row in rows) WattsText(D("meter_compare", "date" to shownDate(row.at), "reading" to wattsNumber(row.value)))
        // As on web: the latest bill can be checked from the log.
        ws.bills.values.sortedWith(compareByDescending<BillRecord> { it.end }.thenByDescending { it.id }).firstOrNull()?.let { bill ->
            PillButton(D("bill_check_title"), primary = false, onClick = { nav.to(Screen.BillCheck(bill.id)) })
        }
    }
}

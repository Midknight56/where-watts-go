package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.logic.*
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.wherewattsgo.ui.S
import kotlinx.serialization.json.*

data class WattsCut(val id: String, val name: String, val text: String, val kind: String)
data class CutTip(val name: String, val text: String, val side: String?)

fun cutCards(ws: Workspace): List<WattsCut> {
    val bill = ws.latestBill ?: return emptyList()
    val days = periodDays(bill.start, bill.end) ?: return emptyList()
    val rate = allInRate(bill.use) ?: return emptyList()
    val candidates = ws.things.values.mapNotNull { thing ->
        // A thing that already runs all day (a fridge) has no hour to cut, as on web.
        if (thing.use.hours >= 24.0) return@mapNotNull null
        val saving = savings(thing.use, days, rate) ?: return@mapNotNull null
        (thing to saving).takeIf { saving.kwh > 0 && saving.cost != null }
    }.sortedByDescending { it.second.kwh }.take(5)
    val names = candidates.map { it.first.use.name }
    return candidates.mapNotNull { (thing, saving) ->
        val name = thing.use.name
        val text = fillCut(name, S("cut_builtin"), names, saving, ws.currency).word("text")
        text?.let { WattsCut(thing.id, name, it, "one_hour_less") }
    }
}

suspend fun Core.writeCuts(onDeviceTimeout: () -> Unit = {}): CutTip? {
    val cuts = cutCards(workspace.value)
    if (cuts.isEmpty()) return null
    val names = cuts.map { it.name }
    val prompt = wattsPrompt(F7_CUTS, mapOf("thing_names" to JsonArray(names.map(::JsonPrimitive)).toString()))
    val result = preferCloud(F7_CUTS, prompt)
    if (result.deviceTimedOut) onDeviceTimeout()
    val entries = (result.answer?.get("cuts") as? JsonArray)?.filterIsInstance<JsonObject>().orEmpty()
    val candidates = if (result.side == Side.DEVICE) entries.filter { it.word("thing_name") == names.first() } else entries
    val answer = candidates.singleOrNull()
    val name = answer?.word("thing_name")
    val text = answer?.word("text")
    val tip = if (name != null && text != null && checkCutTip(name, text, names)) {
        CutTip(name, text, result.side?.name?.lowercase())
    } else null
    if (tip == null || tip.side != null) {
        telemetry.log("cut_write", mapOf("count" to cuts.size, "source" to (tip?.side ?: "builtin")))
    }
    return tip
}

fun Core.setCutDone(cut: WattsCut, done: Boolean): Boolean = save({ ws ->
    if (cut.id !in ws.things) null else ws.copy(doneCuts = if (done) ws.doneCuts + cut.id else ws.doneCuts - cut.id)
}).also { if (it && done) telemetry.log("cut_done", mapOf("kind" to cut.kind)) }

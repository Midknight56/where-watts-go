package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.core.Side
import com.midknightltd.wherewattsgo.logic.*
import com.midknightltd.wherewattsgo.ui.S
import kotlinx.serialization.json.*

/** [side]: which side worded the line, "device" or "cloud"; null for a line the app worded. */
data class WattsCut(val id: String, val name: String, val text: String, val kind: String, val side: String? = null)

suspend fun Core.writeCuts(onDeviceTimeout: () -> Unit = {}): List<WattsCut> {
    val ws = workspace.value
    val bill = ws.latestBill ?: return emptyList()
    val days = periodDays(bill.start, bill.end) ?: return emptyList()
    val rate = allInRate(bill.use) ?: return emptyList()
    val candidates = ws.things.values.mapNotNull { thing ->
        val saving = savings(thing.use, days, rate) ?: return@mapNotNull null
        (thing to saving).takeIf { saving.kwh > 0 }
    }.sortedByDescending { it.second.kwh }.take(5)
    if (candidates.isEmpty()) return emptyList()
    val names = candidates.map { it.first.use.name }
    val prompt = wattsPrompt(F7_CUTS, mapOf("thing_names" to JsonArray(names.map(::JsonPrimitive)).toString()))
    val result = preferCloud(F7_CUTS, prompt)
    if (result.deviceTimedOut) onDeviceTimeout()
    val answer = (result.answer?.get("cuts") as? JsonArray).orEmpty().filterIsInstance<JsonObject>()
        .map { it.plainAt("thing_name", change = ::plainName).plainAt("text") }
    var usedModel = false
    val cuts = candidates.mapNotNull { (thing, saving) ->
        val name = thing.use.name
        val proposed = answer.firstOrNull { it.word("thing_name") == name }?.word("text")
        val modelText = proposed?.let { fillCut(name, it, names, saving, ws.currency).word("text") }
        if (modelText != null) usedModel = true
        val text = modelText ?: fillCut(name, S("cut_builtin"), names, saving, ws.currency).word("text")
        text?.let { WattsCut(thing.id, name, it, "one_hour_less", result.side?.name?.lowercase().takeIf { modelText != null }) }
    }
    telemetry.log("cut_write", mapOf("count" to cuts.size, "source" to when {
        !usedModel -> "builtin"
        result.side == Side.CLOUD -> "cloud"
        else -> "device"
    }))
    return cuts
}

fun Core.setCutDone(cut: WattsCut, done: Boolean): Boolean = save({ ws ->
    if (cut.id !in ws.things) null else ws.copy(doneCuts = if (done) ws.doneCuts + cut.id else ws.doneCuts - cut.id)
}).also { if (it && done) telemetry.log("cut_done", mapOf("kind" to cut.kind)) }

package com.midknightltd.wherewattsgo.ui

import androidx.compose.material3.Text
import androidx.compose.runtime.*
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*

/**
 * The one sentence answer, then the meter card: the line from the meter, the bar, and a wire down to each thing, then
 * the estimate notice. Home shows the latest bill ([billId] null); the Split screen shows the one chosen.
 * Each thing's row opens the thing.
 */
@Composable
internal fun BillBreakdown(core: Core, nav: NavState, billId: String? = null) {
    val ws by core.workspace.collectAsState()
    val bill = if (billId == null) ws.latestBill else ws.bills[billId]
    val split = core.wattsSplit(bill)
    if (split.slices.isEmpty() && split.billed == null) {
        if (bill == null) Text(D("home_no_bill"), style = Type.small, color = Tokens.p.secondText)
        return
    }
    // The slices are the things that have an energy figure, in the same order the split used.
    val measured = ws.things.values.sortedWith(compareBy({ it.at }, { it.id })).filter { energyPerDay(it.use).kwh != null }
    val largest = split.slices.maxByOrNull { it.kwh }
    largest?.cost?.takeIf { split.state != "over" }
        ?.let { Statement(D("thing_bill_share", "thing" to largest.name, "share" to formatBillShare(it, ws.currency))) }
    val rows = split.slices.mapIndexed { i, slice ->
        val sub = if (split.state == "no_bill") D("day_kwh", "kwh" to wattsNumber(slice.kwh)) else sliceLine(split, slice, ws.currency)
        val id = measured.getOrNull(i)?.id
        MeterRow(slice.name, sub, if (id != null) ({ nav.to(Screen.Thing(id)) }) else null)
    }
    MeterCard(split, line = splitLine(split), rows = rows)
    if (split.billed != null) Text(D("estimate_notice"), style = Type.small, color = Tokens.p.secondText)
    if (split.state == "over") Text(D("label_maximum"), style = Type.small, color = Tokens.p.secondText)
}

@Composable
internal fun SplitScreen(core: Core, nav: NavState, billId: String?) {
    val ws by core.workspace.collectAsState()
    val bill = if (billId == null) ws.latestBill else ws.bills[billId]
    val split = core.wattsSplit(bill)
    LaunchedEffect(split.state) { core.telemetry.log("bill_split", mapOf("state" to split.state)) }
    ScreenFrame(D("split_title"), onBack = { nav.back() }) {
        if (bill == null) WattsText(D("no_bills"))
        if (ws.things.isEmpty()) WattsText(D("no_things"))
        BillBreakdown(core, nav, billId)
        ActionButton(D("fix_hours"), primary = false, onClick = { nav.to(Screen.Hours) })
        ws.things.values.forEach { thing ->
            ActionButton(D("fix_percent") + " " + thing.use.name, primary = false,
                onClick = { nav.to(Screen.Thing(thing.id, edit = true)) })
        }
    }
}

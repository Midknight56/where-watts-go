package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.unit.dp
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*

@Composable
internal fun SplitSummary(split: BillSplit, currency: String) {
    if (split.slices.isEmpty() && split.billed == null) return
    val total = maxOf(split.billed ?: 0.0, split.explained)
    val palette = Tokens.p
    val colors = listOf(palette.accent, palette.main, palette.deviceChip, palette.cloudChip, palette.waiting)
    if (total > 0) Canvas(Modifier.fillMaxWidth().height(20.dp)) {
        var x = 0f
        for ((index, slice) in split.slices.withIndex()) {
            val width = (size.width * (slice.kwh / total)).toFloat()
            if (width > 0) drawLine(colors[index % colors.size], Offset(x, center.y), Offset(x + width, center.y),
                strokeWidth = (6 + 10 * (slice.kwh / total)).dp.toPx(), cap = StrokeCap.Butt)
            x += width
        }
        if (split.unexplained != null) drawLine(palette.secondText, Offset(x, center.y), Offset(size.width, center.y), 6.dp.toPx())
    }
    split.slices.maxByOrNull { it.kwh }?.let { largest ->
        val cost = largest.cost
        if (cost != null && split.state != "over") {
            WattsText(D("thing_bill_share", "thing" to largest.name, "share" to formatBillShare(cost, currency)), bold = true)
        }
    }
    splitLine(split)?.let { WattsText(it, bold = true) }
    if (split.billed != null) WattsText(D("estimate_notice"))
    if (split.state == "over") WattsText(D("label_maximum"))
    for (slice in split.slices) {
        WattsText(slice.name, bold = true)
        if (split.state == "no_bill") WattsText(D("day_kwh", "kwh" to wattsNumber(slice.kwh)))
        else WattsText(sliceLine(split, slice, currency))
    }
    split.unexplained?.let { WattsText(D("unexplained")); WattsText(D("energy_kwh", "kwh" to wattsNumber(it))) }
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
        SplitSummary(split, ws.currency)
        ActionButton(D("fix_hours"), primary = false, onClick = { nav.to(Screen.Hours) })
        ws.things.values.forEach { thing ->
            ActionButton(D("fix_percent") + " " + thing.use.name, primary = false,
                onClick = { nav.to(Screen.Thing(thing.id, edit = true)) })
        }
    }
}

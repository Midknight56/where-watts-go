package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.*
import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.logic.checkEstimatedBill
import com.midknightltd.wherewattsgo.logic.wattsNumber

@Composable
internal fun BillCheckScreen(core: Core, nav: NavState, billId: String) {
    val ws by core.workspace.collectAsState()
    val bill = ws.bills[billId]
    ScreenFrame(D("bill_check_title"), onBack = { nav.back() }) {
        if (bill == null) {
            WattsText(D("no_bills"))
        } else {
            val onDate = ws.readings.values.filter { it.at.take(10) == bill.end }.maxByOrNull { it.at }
            val result = checkEstimatedBill(bill.end, bill.kind, bill.current, onDate?.reading)
            val outcome = if (result.differs) "readings_differ" else bill.kind
            LaunchedEffect(bill.id, outcome) { core.telemetry.log("bill_check", mapOf("outcome" to outcome)) }
            WattsText(shownPeriod(bill.start, bill.end), bold = true)
            WattsText(D(when (bill.kind) {
                "estimated" -> "bill_estimated"
                "read" -> "bill_read"
                else -> "bill_unknown"
            }))
            if (result.differs) WattsText(D("bill_readings_differ"))
            SectionTitle(D("from_bill"))
            bill.previous?.let { WattsText(D("meter_compare", "date" to shownDate(bill.start), "reading" to wattsNumber(it))) }
            bill.current?.let { WattsText(D("meter_compare", "date" to shownDate(bill.end), "reading" to wattsNumber(it))) }
            SectionTitle(D("from_meter"))
            ws.readings.values.sortedBy { it.at }.forEach {
                WattsText(D("meter_compare", "date" to shownDate(it.at), "reading" to wattsNumber(it.value)))
            }
            if (result.estimated) {
                ActionButton(D("open_note"), primary = true, onClick = {
                    nav.to(Screen.Note(billId, if (result.differs) "readings_differ" else "estimated"))
                })
            }
        }
    }
}

package com.midknightltd.wherewattsgo.ui

import androidx.compose.material3.Text
import androidx.compose.runtime.*
import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.logic.checkEstimatedBill
import com.midknightltd.wherewattsgo.logic.wattsNumber

@Composable
internal fun BillCheckScreen(core: Core, nav: NavState, billId: String) {
    val ws by core.workspace.collectAsState()
    val bill = ws.bills[billId]
    // The next step (Open note) is pinned at the bottom, so it is known before the frame is drawn.
    val onDate = bill?.let { b -> ws.readings.values.filter { it.at.take(10) == b.end }.maxByOrNull { it.at } }
    val checked = bill?.let { checkEstimatedBill(it.end, it.kind, it.current, onDate?.reading) }
    ScreenFrame(D("bill_check_title"), onBack = { nav.back() },
        bottom = if (bill != null && checked?.estimated == true) ({
            ActionButton(D("open_note"), primary = true, icon = "sticky_note_2", onClick = {
                nav.to(Screen.Note(billId, if (checked.differs) "readings_differ" else "estimated"))
            })
        }) else null) {
        if (bill == null) {
            WattsText(D("no_bills"))
        } else {
            val result = checked!!
            val outcome = if (result.differs) "readings_differ" else bill.kind
            LaunchedEffect(bill.id, outcome) { core.telemetry.log("bill_check", mapOf("outcome" to outcome)) }
            Text(shownPeriod(bill.start, bill.end), style = Type.bodyBold, color = Tokens.p.secondText)
            Notice(D(when (bill.kind) {
                "estimated" -> "bill_estimated"
                "read" -> "bill_read"
                else -> "bill_unknown"
            }))
            if (result.differs) Notice(D("bill_readings_differ"), plain = true)
            ReadingCards(listOf(
                ReadingCardData(D("from_bill"), "receipt_long", listOfNotNull(
                    bill.previous?.let { D("meter_compare", "date" to shownDate(bill.start), "reading" to wattsNumber(it)) },
                    bill.current?.let { D("meter_compare", "date" to shownDate(bill.end), "reading" to wattsNumber(it)) })),
                ReadingCardData(D("from_meter"), "electric_meter", ws.readings.values.sortedBy { it.at }.map {
                    D("meter_compare", "date" to shownDate(it.at), "reading" to wattsNumber(it.value))
                }, meter = true),
            ))
        }
    }
}

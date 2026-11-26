package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.launch

@Composable
internal fun CutsScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val cards = remember(ws) { cutCards(ws) }
    var editedCuts by remember(ws.things, ws.latestBill, ws.currency) { mutableStateOf<List<WattsCut>?>(null) }
    val cuts = editedCuts ?: cards
    var tip by remember { mutableStateOf<CutTip?>(null) }
    var busy by remember { mutableStateOf(false) }
    var deviceTimedOut by remember { mutableStateOf(false) }
    var chosen by rememberSaveable { mutableStateOf("") }
    var watts by rememberSaveable { mutableStateOf("") }
    var replacementError by remember { mutableStateOf(false) }

    ScreenFrame(D("cut_list_title"), onBack = { nav.back() }) {
        val bill = ws.latestBill
        if (cards.isEmpty()) WattsText(D("cut_empty"))
        PillButton(D("write"), primary = false, icon = "edit_note", fit = true, enabled = !busy && cards.isNotEmpty(), onClick = {
            scope.launch {
                busy = true
                deviceTimedOut = false
                tip = null
                editedCuts = null
                try { tip = core.writeCuts { deviceTimedOut = true } } finally { busy = false }
            }
        })
        if (busy) WattsText(D("writing"))
        if (deviceTimedOut) WattsText(D("device_read_timeout"))
        tip?.takeIf { checkCutTip(it.name, it.text, cuts.map(WattsCut::name)) }?.let {
            WattsText(it.text)
            it.side?.let { source -> SourceChip(source) }
        }
        if (cuts.isNotEmpty()) {
            for (cut in cuts) {
                val done = cut.id in ws.doneCuts
                BoardCard(padding = PaddingValues(Tokens.gap)) {
                    Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                        CardHead(cut.name, "content_cut")
                        Text(cut.text, style = Type.body, color = Tokens.p.text)
                        PillButton(D(if (done) "cut_undone" else "mark_done"), primary = !done, icon = if (done) null else "check",
                            onClick = { core.setCutDone(cut, !done) })
                    }
                }
            }
            PillButton(D("export_cut"), primary = false, onClick = {
                shareWatts(context, D("cut_list_title"), cuts.joinToString("\n\n") { "${it.name}\n${it.text}" })
            })
        }
        if (bill != null && ws.things.isNotEmpty()) {
            SectionTitle(D("cut_lower_watts"))
            val options = ws.things.values.filter { energyPerDay(it.use).watts != null }.map { it.id to it.use.name }
            if (options.isNotEmpty()) {
                ChoiceRow(D("thing_name"), options, selected = chosen, onSelect = { chosen = it; replacementError = false })
                WattsField(D("replacement"), watts, { watts = it; replacementError = false }, numeric = true)
                if (replacementError) ErrorLine(D("required_fields"))
                PillButton(D("confirm"), primary = false, enabled = chosen.isNotBlank() && watts.isNotBlank(), onClick = {
                    val thing = ws.things[chosen]
                    val newWatts = watts.toDoubleOrNull()
                    val days = periodDays(bill.start, bill.end)
                    val saving = if (thing != null && newWatts != null && days != null)
                        savings(thing.use, days, allInRate(bill.use), newWatts) else null
                    val cost = saving?.cost
                    if (thing == null || cost == null || saving.kwh <= 0) replacementError = true
                    else {
                        val text = D("saving", "energy" to D("energy_kwh", "kwh" to wattsNumber(saving.kwh)),
                            "money" to formatWholeCost(cost, ws.currency))
                        tip = null
                        val cut = WattsCut(thing.id, thing.use.name, text, "lower_watts")
                        editedCuts = (cuts.filterNot { it.id == thing.id } + cut).takeLast(5)
                    }
                })
            }
        }
    }
}

package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.data.currency
import com.midknightltd.wherewattsgo.data.latestBill
import com.midknightltd.wherewattsgo.data.wattsSplit

@Composable
fun HomeScreen(core: Core, nav: NavState) {
    val loadProblem by core.loadProblem.collectAsState()
    val ws by core.workspace.collectAsState()
    ScreenFrame(title = D("home_title"), modifier = Modifier.testTag("home-screen")) {
        if (loadProblem != null) {
            ErrorLine(S("err.load"))
            ActionButton(text = S("common.retry"), primary = true, onClick = { core.reload() })
        } else {
            if (ws.things.isEmpty() && ws.bills.isEmpty()) WattsText(S("home.empty"))
            val split = core.wattsSplit()
            SplitSummary(split, ws.currency)
            if (ws.latestBill == null) WattsText(D("home_no_bill"))
            ws.things.values.sortedBy { it.at }.forEach { thing ->
                ActionButton(thing.use.name, primary = false, onClick = { nav.to(Screen.Thing(thing.id)) })
            }
            ActionButton(D("add_thing"), primary = true, onClick = { nav.to(Screen.Thing()) })
            ActionButton(D("add_bill"), primary = false, onClick = { nav.to(Screen.Bills(add = true)) })
            ActionButton(D("bills_title"), primary = false, onClick = { nav.to(Screen.Bills()) })
            ActionButton(D("split_action"), primary = false, onClick = { nav.to(Screen.Split()) })
            ActionButton(D("cut_list_title"), primary = false, onClick = { nav.to(Screen.Cuts) })
            ActionButton(D("hours_title"), primary = false, onClick = { nav.to(Screen.Hours) })
            ActionButton(D("meter_title"), primary = false, onClick = { nav.to(Screen.Meter) })
            ActionButton(D("rates_title"), primary = false, onClick = { nav.to(Screen.Rates) })
        }
    }
}

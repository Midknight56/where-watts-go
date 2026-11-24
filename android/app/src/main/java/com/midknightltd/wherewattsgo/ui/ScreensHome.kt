package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.data.latestBill

@OptIn(ExperimentalLayoutApi::class)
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
            BillBreakdown(core, nav)
            // The two first steps side by side; each takes its own line when there is no room.
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                ActionButton(D("add_thing"), primary = true, icon = "add", modifier = Modifier.widthIn(min = 140.dp).weight(1f), onClick = { nav.to(Screen.Thing()) })
                ActionButton(D("add_bill"), primary = false, modifier = Modifier.widthIn(min = 140.dp).weight(1f), onClick = { nav.to(Screen.Bills(add = true)) })
            }
            ListCard {
                ListRow(D("hours_title"), lead = "schedule", leadTint = Tokens.p.accent, onClick = { nav.to(Screen.Hours) })
                if (ws.latestBill != null) ListRow(D("split_action"), lead = "call_split", leadTint = Tokens.p.accent, divider = true, onClick = { nav.to(Screen.Split()) })
                ListRow(D("cut_list_title"), lead = "content_cut", leadTint = Tokens.p.accent, divider = true, onClick = { nav.to(Screen.Cuts) })
            }
        }
    }
}

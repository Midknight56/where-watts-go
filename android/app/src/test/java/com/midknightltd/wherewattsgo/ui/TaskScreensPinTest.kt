package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/**
 * A task screen (a form with one next step: Save) pins that step at the bottom and the tab bar steps aside, as on the
 * board. A screen with no single next step (Home, Bills, Cut list, About and the like) keeps the tab bar.
 */
@RunWith(RobolectricTestRunner::class)
class TaskScreensPinTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    private fun tabs() = rule.onAllNodes(SemanticsMatcher("a tab") { it.config.getOrNull(SemanticsProperties.Role) == Role.Tab }).fetchSemanticsNodes().size
    private fun pinned() = rule.onAllNodes(hasTestTag("bottom-action")).fetchSemanticsNodes().size

    @Test fun taskScreensPinTheirNextStepAndHideTheTabBar() {
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeBill()
        val ws = world.core.workspace.value
        val thing = ws.things.values.first().id
        val bill = ws.bills.values.first().id
        val faults = mutableListOf<String>()
        fun open(name: String, to: Screen, pinnedWanted: Boolean, act: () -> Unit = {}) {
            screen.value = to
            rule.waitForIdle()
            act(); rule.waitForIdle()
            val p = pinned(); val t = tabs()
            if (pinnedWanted && (p != 1 || t != 0)) faults += "$name: $p pinned bars, $t tabs (wanted 1 and 0)"
            if (!pinnedWanted && (p != 0 || t != 4)) faults += "$name: $p pinned bars, $t tabs (wanted 0 and 4)"
        }
        // Task screens.
        open("thing-new", Screen.Thing(), true)
        open("thing-edit", Screen.Thing(thing, edit = true), true)
        open("thing", Screen.Thing(thing), true)
        open("bill-add", Screen.Bills(add = true), true) { rule.judgeTap("Type the bill", scroll = true) }
        open("hours", Screen.Hours, true)
        open("meter", Screen.Meter, true) { rule.judgeTap(D("meter_type"), scroll = true) }
        open("bill-check", Screen.BillCheck(bill), false)
        // Screens that keep the tab bar.
        open("home", Screen.Main(MainTab.Home), false)
        open("bills", Screen.Bills(), false)
        open("cuts", Screen.Cuts, false)
        open("more", Screen.Main(MainTab.More), false)
        open("about", Screen.AboutScreen, false)
        assertEquals(emptyList<String>(), faults)
    }
}

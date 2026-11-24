package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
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
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import kotlin.test.fail

/**
 * Every screen on every phone in the table (320 dp at 200% text included), with the judge walk's data: the layout
 * rules measured on the live tree (touch size, 16 from the edges, 8 inside a button, 12 between controls, no cut
 * text, no broken word).
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
class PhonesFitTest(private val phone: Phone) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun phones(): List<Array<Any>> = PHONES.map { arrayOf<Any>(it) }
    }

    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() {
        TestShared.install()
        RuntimeEnvironment.setQualifiers("w${phone.w}dp-h${phone.h}dp-xxhdpi")
        RuntimeEnvironment.setFontScale(phone.fontScale)
        LinearFont.on(phone.fontScale)
    }

    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    @Test fun everyScreenFits() {
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        val faults = mutableListOf<String>()
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        fun check(name: String, to: Screen) {
            screen.value = to
            rule.waitForIdle()
            CaptureKit.save(rule, "${phone.name}/$name")
            val problems = CaptureKit.layoutProblems(rule, phone.w, rule.density.density)
            if (problems.isNotEmpty()) faults += "$name on ${phone.name}:\n" + problems.joinToString("\n")
        }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeThing("Fridge", "100", "24", "100")
        rule.addJudgeThing("Fan", "100", "8", "100")
        rule.addJudgeThing("TV", "200", "4", "100")
        rule.addJudgeThing("Light", "100", "12", "100")
        rule.addJudgeBill()
        val ws = world.core.workspace.value
        val thing = ws.things.values.sortedBy { it.at }.first().id
        val bill = ws.bills.values.first().id
        check("home", Screen.Main(MainTab.Home))
        check("thing", Screen.Thing(thing))
        check("thing-edit", Screen.Thing(thing, edit = true))
        check("thing-new", Screen.Thing())
        check("hours", Screen.Hours)
        check("bills", Screen.Bills())
        check("bill-add", Screen.Bills(add = true))
        check("split", Screen.Split(bill))
        check("cuts", Screen.Cuts)
        check("meter", Screen.Meter)
        check("bill-check", Screen.BillCheck(bill))
        check("note-estimated", Screen.Note(bill, "estimated"))
        check("rates", Screen.Rates)
        check("more", Screen.Main(MainTab.More))
        check("model-check", Screen.GateScreen)
        check("what-goes-up", Screen.WhatGoesUpScreen())
        check("ledger", Screen.LedgerScreen)
        check("about", Screen.AboutScreen)
        if (faults.isNotEmpty()) fail(faults.joinToString("\n\n"))
    }
}

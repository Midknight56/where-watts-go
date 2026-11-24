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
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

/**
 * Design hand off pictures: every screen on a Pixel 4a (393 x 851 dp), with the judge walk's data (five things and
 * one bill). Each picture goes to build/captures/pixel4a-393x851/<screen>.png. Run with
 * :app:testDebugUnitTest --tests '*ScreenPicturesTest*'.
 */
@RunWith(RobolectricTestRunner::class)
class ScreenPicturesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val phone = PHONES.first { it.name == "pixel4a-393x851" }

    @Before fun setUp() {
        TestShared.install()
        RuntimeEnvironment.setQualifiers("w${phone.w}dp-h${phone.h}dp-xxhdpi")
    }

    @After fun tearDown() = scope.cancel()

    @Test fun everyScreen() {
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        var n = 0
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        fun shoot(name: String) {
            rule.waitForIdle()
            n += 1
            CaptureKit.save(rule, "${phone.name}/%02d-$name".format(n))
        }
        fun open(name: String, to: Screen) {
            screen.value = to
            shoot(name)
        }

        shoot("tour")
        rule.startJudgeWorkspace()
        shoot("home-empty")
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeThing("Fridge", "100", "24", "100")
        rule.addJudgeThing("Fan", "100", "8", "100")
        rule.addJudgeThing("TV", "200", "4", "100")
        rule.addJudgeThing("Light", "100", "12", "100")
        rule.addJudgeBill()
        val ws = world.core.workspace.value
        val thing = ws.things.values.sortedBy { it.at }.first().id
        val bill = ws.bills.values.first().id
        open("home", Screen.Main(MainTab.Home))
        open("thing-new", Screen.Thing())
        open("thing", Screen.Thing(thing))
        open("thing-edit", Screen.Thing(thing, edit = true))
        open("hours", Screen.Hours)
        open("bills", Screen.Bills())
        open("bill-add", Screen.Bills(add = true))
        open("split", Screen.Split(bill))
        open("cuts", Screen.Cuts)
        open("meter", Screen.Meter)
        open("bill-check", Screen.BillCheck(bill))
        open("note-estimated", Screen.Note(bill, "estimated"))
        open("rates", Screen.Rates)
        open("more", Screen.Main(MainTab.More))
        open("model-check", Screen.GateScreen)
        open("what-goes-up", Screen.WhatGoesUpScreen())
        open("ledger", Screen.LedgerScreen)
        open("about", Screen.AboutScreen)
    }
}

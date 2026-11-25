package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.wherewattsgo.data.BillRecord
import com.midknightltd.wherewattsgo.data.saveBill
import com.midknightltd.wherewattsgo.data.saveReading
import com.midknightltd.wherewattsgo.data.saveThing
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Drawn text stands out from what is behind it, measured on the pixels (CaptureKit.contrastProblems). A palette test
 * checks only the pairs it lists: a sister app drew "Ready to send." in a chip's fill colour on a white card (1.05 to 1)
 * and every palette pair still passed.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ContrastCheckTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    /** The check catches what it is for: pale words on white are named, dark words on white are not. */
    @Test fun aPlantedPaleTextIsNamed() {
        rule.setContent {
            Column(Modifier.background(Color.White)) {
                Text("Pale words", color = Color(0xFFCDEFE6))
                Text("Dark words", color = Color(0xFF0B2233))
                Text("Gone words", color = Color.White)
                Text("!", color = Color(0xFF0B2233))
            }
        }
        val named = CaptureKit.contrastProblems(rule)
        assertTrue(named.size == 2 && "Pale words" in named[0] && "Gone words" in named[1],
            "the pale and the white on white words are named, the dark words and the dark \"!\" are not: $named")
    }

    private fun everyScreen(): List<String> {
        val out = mutableListOf<String>()
        val screen = mutableStateOf<Screen?>(null)
        val w = DebugWorld(scope)
        runBlocking { w.core.start() }
        Seed.workspace(w.core)
        assertTrue(w.core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        assertTrue(w.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000, kind = "estimated")))
        assertTrue(w.core.saveReading("2026-10-31", 1000.0))
        rule.setContent { screen.value?.let { s -> key(s) { WhereWattsGoApp(w.core, initialScreen = s) } } }
        val screens = listOf(Screen.Tour, Screen.Setup, *MainTab.entries.map { Screen.Main(it) }.toTypedArray(),
            Screen.GateScreen, Screen.WhatGoesUpScreen(), Screen.LedgerScreen, Screen.AboutScreen, Screen.Thing(),
            Screen.Thing("thing-1"), Screen.Thing("thing-1", edit = true), Screen.Hours, Screen.Bills(), Screen.Bills(add = true),
            Screen.Split("bill-1"), Screen.Cuts, Screen.Meter, Screen.BillCheck("bill-1"),
            Screen.Note("bill-1", "estimated"), Screen.Rates)
        for (s in screens) {
            rule.runOnIdle { screen.value = s }
            rule.waitForIdle()
            out += CaptureKit.contrastProblems(rule).map { "$s: $it" }
        }
        return out
    }

    @Config(qualifiers = "w390dp-h844dp-notnight") @Test fun everyScreenReadsInLight() = assertEquals(emptyList(), everyScreen())
    @Config(qualifiers = "w390dp-h844dp-night") @Test fun everyScreenReadsInDark() = assertEquals(emptyList(), everyScreen())
}

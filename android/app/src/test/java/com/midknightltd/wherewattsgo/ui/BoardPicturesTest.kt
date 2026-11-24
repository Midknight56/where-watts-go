package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.wherewattsgo.data.saveBill
import com.midknightltd.wherewattsgo.data.saveReading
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

/**
 * The receipt pictures: the four screens of the design board, light and dark, at 390 and at 320 with 200% text,
 * named like the board frames (<screen>--390-light.png) so a frame and the app sit side by side. The 200% pictures are
 * tall, so the whole screen shows. Run with --tests '*BoardPicturesTest*'; pictures go to build/captures/board.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
class BoardPicturesTest(private val mode: String, private val w: Int, private val h: Int, private val font: Float, private val night: Boolean) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun modes(): List<Array<Any>> = listOf(
            arrayOf("390-light", 390, 844, 1f, false),
            arrayOf("390-dark", 390, 844, 1f, true),
            arrayOf("320x200-light", 320, 1900, 2f, false),
            arrayOf("320x200-dark", 320, 1900, 2f, true),
        )
    }

    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() {
        TestShared.install()
        RuntimeEnvironment.setQualifiers("w${w}dp-h${h}dp-${if (night) "night" else "notnight"}-xxhdpi")
        RuntimeEnvironment.setFontScale(font)
    }

    @After fun tearDown() = scope.cancel()

    @Test fun boardScreens() {
        // As on a phone: touch mode, so no tab draws a focus mark (Robolectric starts in keyboard mode).
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeBill()
        // The board's Bill check: an estimated bill with its readings (Oct 1: 600, Oct 31: 1000) and a meter reading.
        val first = world.core.workspace.value.bills.values.first()
        world.core.saveBill(first.copy(kind = "estimated", previous = 600.0, current = 1000.0))
        world.core.saveReading("2026-10-31", 1000.0)
        val ws = world.core.workspace.value
        val thing = ws.things.values.first().id
        val bill = ws.bills.values.first().id
        fun shoot(name: String, to: Screen, reopen: Boolean = true) {
            if (reopen) screen.value = to
            rule.waitForIdle()
            CaptureKit.save(rule, "board/$name--$mode")
        }
        shoot("01-home", Screen.Main(MainTab.Home))
        shoot("02-thing", Screen.Thing(thing))
        // The board's Cut list is after Write: one cut for the A/C.
        screen.value = Screen.Cuts
        rule.waitForIdle()
        rule.judgeTap("Write")
        rule.waitForIdle()
        shoot("03-cut-list", Screen.Cuts, reopen = false)
        shoot("04-bill-check", Screen.BillCheck(bill))
    }
}

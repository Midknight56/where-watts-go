package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.graphics.asAndroidBitmap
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
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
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
        LinearFont.on(font)
    }

    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    @Test fun boardScreens() {
        // As on a phone: touch mode, so no tab draws a focus mark (Robolectric starts in keyboard mode).
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        // No press ripple: Robolectric never ends one, so a tab would show a grey patch that is not in the app.
        rule.setContent {
            androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalRippleConfiguration provides null) {
                key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) }
            }
        }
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
            saveCropped("board/$name--$mode")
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

    /**
     * Saves the whole screen, but cuts the empty space between the content and the bar fixed at the bottom (the 200%
     * pictures are made on a tall screen so nothing scrolls out of view).
     */
    private fun saveCropped(name: String) {
        val bmp = rule.onRoot().captureToImage().asAndroidBitmap()
        val bars = rule.onAllNodes(androidx.compose.ui.test.SemanticsMatcher("a bar") {
            it.config.getOrNull(SemanticsProperties.Role) == Role.Tab || it.config.getOrNull(SemanticsProperties.TestTag) == "bottom-action"
        }).fetchSemanticsNodes()
        val barTop = bars.minOfOrNull { it.boundsInRoot.top.toInt() }?.let { it - 8 } ?: bmp.height
        val bg = bmp.getPixel(2, (barTop - 4).coerceAtLeast(0))
        var last = barTop - 1
        while (last > 0 && (0 until bmp.width).all { bmp.getPixel(it, last) == bg }) last--
        val keep = minOf(barTop, last + 1 + (16 * rule.density.density).toInt())
        val out = android.graphics.Bitmap.createBitmap(bmp.width, keep + (bmp.height - barTop), android.graphics.Bitmap.Config.ARGB_8888)
        val c = android.graphics.Canvas(out)
        c.drawBitmap(bmp, android.graphics.Rect(0, 0, bmp.width, keep), android.graphics.Rect(0, 0, bmp.width, keep), null)
        c.drawBitmap(bmp, android.graphics.Rect(0, barTop, bmp.width, bmp.height), android.graphics.Rect(0, keep, bmp.width, out.height), null)
        val f = java.io.File(CaptureKit.dir, "$name.png")
        f.parentFile?.mkdirs()
        f.outputStream().use { out.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
    }
}

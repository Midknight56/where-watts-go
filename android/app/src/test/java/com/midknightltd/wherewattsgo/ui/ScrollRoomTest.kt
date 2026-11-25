package com.midknightltd.wherewattsgo.ui

import android.graphics.Bitmap
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.midknightltd.wherewattsgo.data.BillRecord
import com.midknightltd.wherewattsgo.data.createWorkspace
import com.midknightltd.wherewattsgo.data.saveBill
import com.midknightltd.wherewattsgo.data.saveThing
import com.midknightltd.wherewattsgo.data.setTourDone
import com.midknightltd.wherewattsgo.logic.ThingUse
import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import kotlinx.coroutines.CompletableDeferred
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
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
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.test.assertTrue

/**
 * A 320 x 568 dp phone at a true 200% text size, with its status and navigation bars: every area that scrolls up and down
 * is at least a quarter of the screen high, so its rows can be reached. Checked plain and while the phone's model
 * downloads (the tallest top there is).
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class ScrollRoomTest(private val screen: String, private val state: String) {
    companion object {
        private val names = listOf("tour", "setup", "home", "bills", "bill-add", "meter", "more", "thing", "thing-new", "hours", "split", "cuts", "bill-check", "note", "rates", "model", "ledger", "about", "what-goes-up", "send-sheet", "clash-sheet")

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0} {1}")
        fun cases(): List<Array<Any>> = names.flatMap { n -> listOf("plain", "downloading").map { arrayOf<Any>(n, it) } }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    /** The phone's own bars: 24 dp above, 48 dp below (three button navigation). */
    private fun phoneBars() {
        val d = rule.density.density
        rule.runOnUiThread {
            val insets = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, (24 * d).toInt(), 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, (48 * d).toInt()))
                .build()
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), insets)
        }
        rule.waitForIdle()
    }

    @Test fun everyScrollingAreaHasAQuarterOfTheScreen() {
        val download = state == "downloading"
        val world = DebugWorld(scope, device = FakeDeviceControl(if (download) DeviceStatus.DOWNLOADING else DeviceStatus.UNAVAILABLE),
            world = FakeWorld(deviceAvailable = false, online = false), online = false)
        if (download) runBlocking { world.core.gate.refresh() }
        val core = world.core
        if (screen == "setup") core.setTourDone(true)
        if (screen != "tour" && screen != "setup") {
            core.createWorkspace("Home")
            core.saveThing(ThingUse("Air conditioner", watts = 1350.0, hours = 8.0, duty = 50.0))
            core.saveThing(ThingUse("Fridge", watts = 100.0, hours = 24.0))
            core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15000))
        }
        val thing = core.workspace.value.things.values.firstOrNull()?.id.orEmpty()
        val start: Screen = when (screen) {
            "send-sheet", "clash-sheet" -> Screen.Main(MainTab.Home)
            "tour" -> Screen.Tour
            "setup" -> Screen.Setup
            "home" -> Screen.Main(MainTab.Home)
            "bills" -> Screen.Bills()
            "bill-add" -> Screen.Bills(add = true)
            "meter" -> Screen.Meter
            "more" -> Screen.Main(MainTab.More)
            "thing" -> Screen.Thing(thing)
            "thing-new" -> Screen.Thing()
            "hours" -> Screen.Hours
            "split" -> Screen.Split("bill-1")
            "cuts" -> Screen.Cuts
            "bill-check" -> Screen.BillCheck("bill-1")
            "note" -> Screen.Note("bill-1", "estimated")
            "rates" -> Screen.Rates
            "model" -> Screen.GateScreen
            "ledger" -> Screen.LedgerScreen
            "about" -> Screen.AboutScreen
            else -> Screen.WhatGoesUpScreen()
        }
        rule.setContent { WhereWattsGoApp(core, initialScreen = start) }
        rule.waitForIdle()
        phoneBars()
        // The two sheets that can open over any screen.
        if (screen == "send-sheet") rule.runOnUiThread {
            core.sheetFlow.value = Core.SheetRequest(Payload("f2_label", "A long line to send. ".repeat(20), emptyList()), CompletableDeferred<Decision>())
        }
        if (screen == "clash-sheet") {
            val field = core.javaClass.getDeclaredField("conflictsFlow").apply { isAccessible = true }
            @Suppress("UNCHECKED_CAST")
            val conflicts = field.get(core) as kotlinx.coroutines.flow.MutableStateFlow<Set<String>>
            rule.runOnUiThread { conflicts.value = setOf("workspace") }
        }
        rule.waitForIdle()
        if (screen.endsWith("-sheet")) {
            val tag = if (screen == "send-sheet") "up-sheet" else "conflict-sheet"
            rule.onNodeWithTag(tag, useUnmergedTree = true).assertExists()
        }
        val d = rule.density.density
        val areas = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange), useUnmergedTree = true)
            .fetchSemanticsNodes().map { it.boundsInRoot.height / d }
        File("build/room").mkdirs()
        File("build/room/$screen-$state.txt").writeText("$screen $state areas=${areas.map { it.toInt() }}")
        val picture = rule.onAllNodes(isRoot()).onFirst().captureToImage().asAndroidBitmap()
        File("build/room/$screen-$state.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        val bars = rule.onAllNodesWithTag("model-bar", useUnmergedTree = true).fetchSemanticsNodes().size
        val withHeader = download && screen != "tour" && screen != "setup"
        assertTrue(bars == if (withHeader) 1 else 0, "$screen ($state): the header's download bar is drawn $bars times")
        assertTrue(areas.isNotEmpty(), "$screen ($state): no area that scrolls")
        assertTrue(areas.all { it >= 568f / 4f }, "$screen ($state): scrolling areas of ${areas.map { it.toInt() }} dp on a 568 dp screen")
    }
}

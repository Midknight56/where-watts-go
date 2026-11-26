package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.data.BillRecord
import com.midknightltd.wherewattsgo.data.F7_CUTS
import com.midknightltd.wherewattsgo.data.F8_NOTE
import com.midknightltd.wherewattsgo.data.saveBill
import com.midknightltd.wherewattsgo.data.saveReading
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.saveThing
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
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
import org.robolectric.annotation.GraphicsMode

/** While the model writes, the cut list and the note say Writing, as on iPhone. Both said Reading (25 Nov 2026). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WriteWordTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install() }
    @After fun tearDown() { scope.cancel() }

    /** [screen] with a model that holds its answer, so the busy words stay up. */
    private fun open(screen: Screen, feature: String) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, side = "ON_DEVICE", text = "{}", delayMs = 600_000)), online = false)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        assertTrue(world.core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        assertTrue(world.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000, kind = "estimated")))
        assertTrue(world.core.saveReading("2026-10-31", 1000.0))
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = screen) }
        rule.waitForIdle()
    }

    private fun shown(words: String) = rule.onAllNodes(hasText(words), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun writeSaysWriting() {
        rule.judgeTap(D("write"), scroll = true)
        rule.waitUntil(5_000) { shown(D("writing")) || shown(S("common.reading")) }
        assertTrue(shown(D("writing")), "the screen says ${S("common.reading")} while it writes")
        assertTrue(!shown(S("common.reading")))
    }

    @Test fun theCutListSaysWritingWhileTheModelWrites() {
        open(Screen.Cuts, F7_CUTS)
        writeSaysWriting()
    }

    @Test fun theNoteSaysWritingWhileTheModelWrites() {
        open(Screen.Note("bill-1", "estimated"), F8_NOTE)
        writeSaysWriting()
    }
}

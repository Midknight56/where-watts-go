package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.semantics.SemanticsActions
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import kotlinx.coroutines.*
import kotlin.test.assertTrue
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class DeviceReadTimeoutTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val words = "This device could not read it. Try again or type it."

    @Before fun setUp() { TestShared.install() }
    @After fun tearDown() { scope.cancel() }

    private fun open(feature: String, screen: Screen) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false), online = false,
            answers = listOf(FakeAnswer(feature, error = "timeout")))
        val core = world.core
        runBlocking { core.start() }
        Seed.workspace(core)
        assertTrue(core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0)))
        assertTrue(core.saveBill(BillRecord("bill-timeout", "2026-10-01", "2026-10-31", 400.0, 15000)))
        rule.setContent { WhereWattsGoApp(core, initialScreen = screen) }
        rule.waitForIdle()
    }

    private fun seeTimeout() {
        rule.waitForIdle()
        rule.onNodeWithText(words).assertExists()
    }

    @Test fun hoursTimeoutLeavesManualSliders() {
        open(F3_HOURS, Screen.Hours)
        rule.judgeFill(D("hours_title"), "Fridge 10 hours")
        rule.judgeTap(D("read_hours"), scroll = true)
        seeTimeout()
        rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsActions.SetProgress))
            .performSemanticsAction(SemanticsActions.SetProgress) { it(10f) }
        rule.onNode(hasText(D("save")) and hasClickAction()).assertIsEnabled()
    }

    @Test fun cutsTimeoutLeavesManualReplacementWatts() {
        open(F7_CUTS, Screen.Cuts)
        rule.judgeTap(D("write"), scroll = true)
        seeTimeout()
        rule.judgeTap("Fridge", scroll = true)
        rule.judgeFill(D("replacement"), "75")
        rule.judgeTap(D("confirm"), scroll = true)
    }

    @Test fun noteTimeoutLetsThePersonTypeAndCopy() {
        open(F8_NOTE, Screen.Note("bill-timeout", "estimated"))
        rule.judgeTap(D("write"), scroll = true)
        seeTimeout()
        rule.judgeFill(D("note_subject_label"), "Please check my bill")
        rule.judgeFill(D("note_body_label"), "Could you check this reading?")
        rule.onNode(hasText(D("copy")) and hasClickAction()).assertIsEnabled()
    }
}

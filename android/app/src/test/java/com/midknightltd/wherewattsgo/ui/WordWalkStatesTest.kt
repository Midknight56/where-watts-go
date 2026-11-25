package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.F3_HOURS
import com.midknightltd.wherewattsgo.data.answerEligibility
import com.midknightltd.wherewattsgo.data.setCloudHelp
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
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
import kotlin.test.assertEquals

/**
 * The states PhonesFitTest does not open, on the smallest phone at the largest text (320 dp, 200%): the tour, setup,
 * the hours pick row, the cut list after Write, the typed meter and rate forms, and the upload sheet. No word may be
 * split across lines, and nothing may break the layout rules.
 */
@RunWith(RobolectricTestRunner::class)
class WordWalkStatesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val faults = mutableListOf<String>()

    @Before fun setUp() {
        TestShared.install()
        RuntimeEnvironment.setQualifiers("w320dp-h568dp-xxhdpi")
        RuntimeEnvironment.setFontScale(2f)
        LinearFont.on(2f)
    }

    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun check(name: String) {
        rule.waitForIdle()
        CaptureKit.save(rule, "words-320/$name")
        val problems = CaptureKit.layoutProblems(rule, 320, rule.density.density)
        if (problems.isNotEmpty()) faults += "$name:\n" + problems.joinToString("\n")
    }

    // The check itself: a heading cut inside a word is a fault, however long the word is (a long word is only allowed to
    // break in running text, where an id or a model name has nowhere else to go).
    @Test fun theCheckSeesACutHeading() {
        rule.setContent {
            Column(Modifier.width(120.dp)) {
                BasicText("Acknowledgements", style = TextStyle(fontSize = 30.sp), modifier = Modifier.semantics { heading() })
                BasicText("Workspace", style = TextStyle(fontSize = 40.sp), modifier = Modifier.asWritten("Workspace", asHeading = true))
            }
        }
        rule.waitForIdle()
        val found = CaptureKit.layoutProblems(rule, 320, rule.density.density).filter { it.startsWith("word split") }
        assertEquals(listOf("word split across lines: \"Acknowledgements\"", "word split across lines: \"Workspace\""), found)
    }

    @Test fun tourAndSetup() {
        val world = DebugWorld(scope)
        rule.setContent { WhereWattsGoApp(world.core) }
        check("tour-1")
        rule.judgeTap("Next"); check("tour-2")
        rule.judgeTap("Next"); check("tour-3")
        rule.judgeTap("Start"); check("setup")
        assertEquals(emptyList<String>(), faults)
    }

    @Test fun statesAfterAnAction() {
        val world = DebugWorld(
            scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(F3_HOURS, text = """{"items":[{"thing_name":"desk fan","hours_per_day":10}]}""")),
        )
        val screen = mutableStateOf<Screen?>(null)
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeBill()
        fun open(to: Screen) { screen.value = to; rule.waitForIdle() }

        open(Screen.Hours)
        rule.judgeFill(D("hours_title"), "desk fan for 10 hours")
        rule.judgeTap(D("read_hours"), scroll = true)
        rule.waitUntil(5000) { rule.onAllNodes(hasText(D("hours_pick_none"))).fetchSemanticsNodes().isNotEmpty() }
        check("hours-pick")

        open(Screen.Cuts)
        rule.judgeTap(D("write"), scroll = true)
        check("cuts-written")

        open(Screen.Meter)
        rule.judgeTap(D("meter_type"), scroll = true)
        check("meter-typed")

        // The cloud is open, so reading a schedule asks first, with the upload sheet.
        world.core.answerEligibility(true, "US")
        world.core.setCloudHelp(true)
        open(Screen.Rates)
        rule.judgeTap(D("rates_paste"), scroll = true)
        check("rates-paste")
        rule.judgeFill(D("rates_paste"), "Energy charge 0.25 per kWh. Service charge 10 a month.")
        rule.judgeTap(D("read_schedule"), scroll = true)
        rule.waitUntil(5000) { rule.onAllNodes(hasTestTag("up-sheet")).fetchSemanticsNodes().isNotEmpty() }
        check("upload-sheet")
        assertEquals(emptyList<String>(), faults)
    }
}

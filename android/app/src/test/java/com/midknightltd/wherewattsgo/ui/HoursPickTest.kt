package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.F3_HOURS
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
import org.robolectric.annotation.Config
import kotlin.test.assertEquals

/**
 * A typed name that is none of the things must not read as the app's own choice (24 Nov 2026, a phone walk: "desk fan"
 * showed one button "Fridge 10 h"). The row names what was typed with its hours, asks which thing it is, offers each
 * thing by name only, and "None of these" drops the row without changing any thing's hours.
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w390dp-h1500dp")
class HoursPickTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    private val line = "desk fan for 10 hours"
    private val withHours = SemanticsMatcher("words with hours") { node ->
        node.config.getOrNull(SemanticsProperties.Text).orEmpty().any { Regex("""\d h\b""").containsMatchIn(it.text) }
    }

    private fun readTheLine(): DebugWorld {
        val world = DebugWorld(
            scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(F3_HOURS, text = """{"items":[{"thing_name":"desk fan","hours_per_day":10}]}""")),
        )
        val screen = mutableStateOf<Screen?>(null)
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.addJudgeThing("Fridge", "100", "8", "100")
        screen.value = Screen.Hours
        rule.waitForIdle()
        rule.judgeFill(D("hours_title"), line)
        rule.judgeTap(D("read_hours"), scroll = true)
        rule.waitUntil(5000) { rule.onAllNodes(hasText("desk fan", substring = true)).fetchSemanticsNodes().size > 1 }
        return world
    }

    private fun hours(world: DebugWorld) = world.core.workspace.value.things.values.single().use.hours
    private fun save() = rule.onNode(hasText(D("save")) and hasClickAction())

    @Test fun aPickRowNamesWhatWasTypedAsksAndPutsNoHoursOnAButton() {
        readTheLine()
        rule.onNodeWithText("desk fan, 10 h").performScrollTo().assertExists()
        rule.onNodeWithText("Which of your things is it?").assertExists()
        rule.onNode(hasText("Fridge") and hasClickAction()).assertExists()
        rule.onNode(hasText("None of these") and hasClickAction()).assertExists()
        assertEquals(0, rule.onAllNodes(hasClickAction() and withHours).fetchSemanticsNodes().size, "no button carries hours")
    }

    @Test fun noneOfTheseDropsTheRowAndChangesNoHours() {
        val world = readTheLine()
        rule.judgeTap("None of these", scroll = true)
        rule.waitForIdle()
        assertEquals(0, rule.onAllNodes(hasText("desk fan, 10 h")).fetchSemanticsNodes().size, "the row is gone")
        assertEquals(8.0, hours(world), "no thing's hours changed")
        save().assertIsNotEnabled()
    }

    @Test fun pickingAThingSetsItsHoursAndDropsTheRow() {
        val world = readTheLine()
        rule.judgeTap("Fridge", scroll = true)
        rule.waitForIdle()
        assertEquals(0, rule.onAllNodes(hasText("desk fan, 10 h")).fetchSemanticsNodes().size, "the row is gone")
        save().assertIsEnabled()
        save().performClick()
        rule.waitForIdle()
        assertEquals(10.0, hours(world))
    }

    // The receipt pictures, 390 wide, light and dark (build/captures/pick).
    @Test @Config(qualifiers = "w390dp-h1300dp-notnight-xxhdpi") fun pictureLight() = picture("pick--390-light")
    @Test @Config(qualifiers = "w390dp-h1300dp-night-xxhdpi") fun pictureDark() = picture("pick--390-dark")

    private fun picture(name: String) {
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        readTheLine()
        rule.waitForIdle()
        CaptureKit.save(rule, "pick/$name")
    }
}

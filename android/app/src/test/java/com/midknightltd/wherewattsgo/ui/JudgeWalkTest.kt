package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.ComposeContentTestRule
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
import kotlin.test.assertTrue
import kotlin.test.assertFalse

@RunWith(RobolectricTestRunner::class)
class JudgeWalkTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun freshStartThroughSplitAndCuts() {
        val world = DebugWorld(scope)
        rule.setContent { WhereWattsGoApp(world.core) }

        rule.startJudgeWorkspace()
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeThing("Fridge", "100", "24", "100")
        rule.addJudgeThing("Fan", "100", "8", "100")
        rule.addJudgeThing("TV", "200", "4", "100")
        rule.addJudgeThing("Light", "100", "12", "100")
        rule.addJudgeBill()

        rule.judgeTap("See the split", scroll = true)
        rule.onNodeWithText("Split").assertIsDisplayed()
        rule.onNodeWithText("Your list explains 318 of 400 kWh.").assertExists()
        rule.onNodeWithText("Unexplained").assertExists()
        val headline = runCatching {
            rule.onNodeWithText("The A/C is $61 of your $150.").assertExists()
        }

        rule.judgeTap("Back")
        rule.judgeTap("Cut list", scroll = true)
        rule.judgeTap("Write", scroll = true)
        val cuts = rule.onAllNodes(hasText("Mark done") and hasClickAction())
        rule.waitUntil(5_000) { cuts.fetchSemanticsNodes().isNotEmpty() }
        val count = cuts.fetchSemanticsNodes().size
        assertTrue(count in 3..5, "Expected 3 to 5 cuts, found $count")
        cuts[0].performScrollTo().performClick()
        rule.onNodeWithText("Mark as not done").assertExists()

        headline.getOrThrow()
    }
}

internal fun ComposeContentTestRule.judgeTap(text: String, scroll: Boolean = false) {
    val button = onNode(hasText(text) and hasClickAction())
    // A button pinned at the bottom (a task screen's next step) is outside the scroll, so it needs no scrolling.
    if (scroll) try { button.performScrollTo() } catch (_: AssertionError) { }
    button.performClick()
}

internal fun ComposeContentTestRule.judgeFill(label: String, value: String) {
    onNodeWithContentDescription(label).performScrollTo().performTextReplacement(value)
}

internal fun ComposeContentTestRule.startJudgeWorkspace() {
    onNodeWithText("See where your power goes").assertIsDisplayed()
    judgeTap("Next")
    onNodeWithText("Works with no signal").assertIsDisplayed()
    judgeTap("Next")
    onNodeWithText("You choose what syncs").assertIsDisplayed()
    judgeTap("Start")
    onNodeWithText("MONEY").performScrollTo().assertIsDisplayed()
    onNodeWithText("USD").performScrollTo().assertIsDisplayed()
    judgeFill("Workspace name", "Home")
    judgeTap("Start my workspace", scroll = true)
    onNodeWithTag("home-screen").assertIsDisplayed()
}

internal fun ComposeContentTestRule.addJudgeThing(
    name: String,
    watts: String,
    hours: String,
    duty: String,
    label: String? = null,
) {
    judgeTap("Add a thing", scroll = true)
    judgeTap("Type the label", scroll = true)
    if (label != null) {
        judgeFill("Type the label", label)
        judgeTap("Read label", scroll = true)
        onNodeWithText("Enter the values from the label.").assertExists()
    }
    judgeFill("Thing", name)
    judgeFill("Watts", watts)
    judgeFill("Hours a day", hours)
    judgeFill("Runs part of the time?", duty)
    judgeTap("Save", scroll = true)
    onNode(hasText(name) and hasClickAction()).assertExists()
}

internal fun ComposeContentTestRule.addJudgeBill() {
    judgeTap("Add a bill", scroll = true)
    judgeTap("Type the bill", scroll = true)
    judgeFill("Bill start date", "2026-10-01")
    judgeFill("Bill end date", "2026-10-31")
    judgeFill("Energy used", "400")
    judgeFill("Total amount", "150.00")
    judgeTap("Save", scroll = true)
    onNodeWithTag("home-screen").assertIsDisplayed()
}

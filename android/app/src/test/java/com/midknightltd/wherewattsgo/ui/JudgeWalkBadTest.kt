package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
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

@RunWith(RobolectricTestRunner::class)
class JudgeWalkBadTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun unreadableLabelSavesTypedValuesOfflineAndWarnsWhenOver() {
        val world = DebugWorld(scope, device = FakeDeviceControl(name = null), online = false)
        rule.setContent { WhereWattsGoApp(world.core) }

        rule.startJudgeWorkspace()
        rule.onNodeWithText("Offline").assertExists()
        rule.addJudgeThing("Heater", "1500", "24", "100", label = "???")
        println("WWGDBG-CLICKS " + rule.onAllNodes(androidx.compose.ui.test.hasClickAction(), useUnmergedTree = false).fetchSemanticsNodes().joinToString(" | ") { (it.config.getOrNull(SemanticsProperties.Text)?.joinToString() ?: "-") + "@" + it.boundsInRoot })
        rule.judgeTap("Heater", scroll = true)
        println("WWGDBG-AFTER " + rule.onAllNodes(androidx.compose.ui.test.SemanticsMatcher("any") { true }, useUnmergedTree = true).fetchSemanticsNodes().mapNotNull { it.config.getOrNull(SemanticsProperties.Text)?.joinToString() }.joinToString(" | "))
        rule.onNodeWithText("Typed value").assertExists()
        rule.onNodeWithText("1,500 W").assertExists()
        rule.judgeTap("Back")
        rule.addJudgeBill()

        rule.judgeTap("See the split", scroll = true)
        rule.onNodeWithText("Split").assertIsDisplayed()
        rule.onNodeWithText("Your list adds up to 1,080 kWh. The bill shows 400 kWh.").assertExists()
        rule.onNodeWithText("Unexplained").assertDoesNotExist()
        val billShareHeadline = Regex("""The .+ is .+ of your .+\.""")
        rule.onNode(SemanticsMatcher("bill share headline: The ... is ... of your ...") { node ->
            node.config.getOrNull(SemanticsProperties.Text).orEmpty().any { billShareHeadline.matches(it.text) }
        }).assertDoesNotExist()
    }
}

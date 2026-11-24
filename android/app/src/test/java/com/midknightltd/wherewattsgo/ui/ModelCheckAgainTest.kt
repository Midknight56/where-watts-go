package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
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

// With no model, "Check again" checks again and then says so by the button, with what to do instead; before, the press
// showed nothing.
@RunWith(RobolectricTestRunner::class)
class ModelCheckAgainTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun checkAgainWithNoModelSaysItIsStillMissingAndWhatToDoInstead() {
        val world = DebugWorld(scope)
        rule.setContent { ScreensModel(world.core, onBack = {}) }
        rule.waitUntil(5_000) { rule.onAllNodesWithText("Check again").fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodesWithText(LINE).assertCountEquals(0)
        rule.onNodeWithText("Check again").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithText(LINE).fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodesWithText(LINE).assertCountEquals(1)
    }
}

private const val LINE = "Still no on device model here. Type the values yourself, or turn on Cloud help in More."

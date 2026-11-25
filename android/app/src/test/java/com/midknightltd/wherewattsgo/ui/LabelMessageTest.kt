package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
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
import org.robolectric.annotation.Config

/**
 * With nothing that can read a label (no phone model, cloud closed), pressing "Read label" must say so where the person
 * is looking. The words sat under every field of the form, off the screen, so the press looked dead (25 Nov 2026, a walk
 * of the release app with no signal).
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w411dp-h891dp")
class LabelMessageTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun readLabelWithNothingToReadItSaysSoOnTheScreen() {
        val world = DebugWorld(scope)
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = null) }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.judgeTap("Add a thing", scroll = true)
        rule.waitForIdle()
        rule.judgeTap(D("label_type"), scroll = true)
        rule.judgeFill(D("label_type"), "Lamp 60 W")
        rule.judgeTap(D("read_label"), scroll = true)
        rule.waitForIdle()
        rule.onNodeWithText(D("no_model_label")).assertIsDisplayed()
    }
}

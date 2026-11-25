package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.wherewattsgo.data.F6_RATES
import com.midknightltd.wherewattsgo.data.MODEL_TEST
import com.midknightltd.wherewattsgo.data.answerEligibility
import com.midknightltd.wherewattsgo.data.grantText
import com.midknightltd.wherewattsgo.data.setCloudHelp
import com.midknightltd.wherewattsgo.data.wattsFeatureIds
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
import kotlin.test.assertEquals

/**
 * This app's design gives no feature a "Do not ask again": a send needs a yes on the sheet. So no feature may keep a
 * standing yes: the sheet has no such tick, and an old saved yes does not skip it.
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w390dp-h1500dp")
class AskAgainTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun noFeatureCanBeRemembered() {
        val core = DebugWorld(scope).core
        assertEquals(emptyList(), (wattsFeatureIds + MODEL_TEST).filter { core.whatGoesUp.canRemember(it) })
    }

    @Test fun theSheetHasNoAskAgainTickAndAnOldYesDoesNotSkipIt() {
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        world.core.answerEligibility(true, "US")
        world.core.setCloudHelp(true)
        world.core.grantText(F6_RATES) // a yes saved by an older build
        screen.value = Screen.Rates
        rule.waitForIdle()
        rule.judgeTap(D("rates_paste"), scroll = true)
        rule.judgeFill(D("rates_paste"), "Energy charge 0.25 per kWh.")
        rule.judgeTap(D("read_schedule"), scroll = true)
        rule.waitUntil(5000) { rule.onAllNodes(hasTestTag("up-sheet")).fetchSemanticsNodes().isNotEmpty() }
        assertEquals(0, rule.onAllNodes(hasTestTag("up-dont-ask")).fetchSemanticsNodes().size, "no do-not-ask-again tick")
    }
}

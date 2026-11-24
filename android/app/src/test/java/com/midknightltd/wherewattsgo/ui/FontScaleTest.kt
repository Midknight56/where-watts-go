package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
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
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import kotlin.test.assertTrue

/**
 * The app follows the text size. What is read is the height of the first drawn line of the Bill check title and of one
 * body line, in px: what is on the screen, not the size asked for.
 *  - "system 2.0": the phone's own 200% setting on Android 14 and newer, which scales large text less than 2x on purpose:
 *    the body grows more than 1.6x and the large title more than 1.2x.
 *  - "linear 2.0": a true 200% (LinearFont: Android 13 and older, and the design board): both are twice the size. The
 *    picture tests and the 200% phones of the fit tests use this, the stricter case.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
class FontScaleTest(private val name: String, private val system: Float, private val linear: Boolean) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun settings(): List<Array<Any>> = listOf(
            arrayOf("normal 1.0", 1f, false),
            arrayOf("system 2.0", 2f, false),
            arrayOf("linear 2.0", 2f, true),
        )
        private val title = mutableMapOf<String, Float>()
        private val body = mutableMapOf<String, Float>()
    }

    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() {
        TestShared.install()
        RuntimeEnvironment.setQualifiers("w320dp-h1900dp-xxhdpi")
        RuntimeEnvironment.setFontScale(system)
        if (linear) LinearFont.on(system)
    }

    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun lineHeight(text: String): Float {
        val node = rule.onAllNodes(SemanticsMatcher("text $text") { n -> n.config.getOrNull(SemanticsProperties.Text)?.any { it.text == text } == true }, useUnmergedTree = true)
            .fetchSemanticsNodes().firstOrNull() ?: error("no '$text' on screen")
        val out = mutableListOf<TextLayoutResult>()
        node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
        return out.first().getLineBottom(0) - out.first().getLineTop(0)
    }

    @Test fun theWordsFollowTheTextSize() {
        val world = DebugWorld(scope)
        val screen = mutableStateOf<Screen?>(null)
        rule.setContent { key(screen.value) { WhereWattsGoApp(world.core, initialScreen = screen.value) } }
        rule.waitForIdle()
        rule.startJudgeWorkspace()
        rule.addJudgeThing("A/C", "1350", "8", "50")
        rule.addJudgeBill()
        screen.value = Screen.BillCheck(world.core.workspace.value.bills.values.first().id)
        rule.waitForIdle()
        title[name] = lineHeight(D("bill_check_title"))
        body[name] = lineHeight(D("bill_unknown"))
        val t1 = title["normal 1.0"] ?: return
        val b1 = body["normal 1.0"] ?: return
        val minBody = if (linear) 1.95f else if (system > 1f) 1.6f else 0f
        val minTitle = if (linear) 1.95f else if (system > 1f) 1.2f else 0f
        assertTrue(body[name]!! >= b1 * minBody, "$name: the body is $b1 at 1.0 and ${body[name]}")
        assertTrue(title[name]!! >= t1 * minTitle, "$name: the title is $t1 at 1.0 and ${title[name]}")
    }
}

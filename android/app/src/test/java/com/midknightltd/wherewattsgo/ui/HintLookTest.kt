package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertTrue

// Field hints read as hints, not as typed text (found on the emulator walk of 24 Nov 2026): the hint ink is lighter
// than typed text but still readable, and the share of time a thing runs shows its unit, as the board's "50%".
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class HintLookTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun close() = scope.cancel()

    private fun contrast(a: Color, b: Color): Float {
        val (hi, lo) = listOf(a.luminance(), b.luminance()).sortedDescending()
        return (hi + 0.05f) / (lo + 0.05f)
    }

    @Test fun aHintIsLighterThanTypedTextAndStillReadable() {
        TestShared.install()
        var surface = Color.Unspecified
        rule.setContent {
            surface = Tokens.p.surface
            HintField(label = "Hours", hint = "Fan all night", text = "", onValueChange = {}, modifier = Modifier.testTag("field"))
        }
        val b = rule.onNodeWithText("Fan all night", useUnmergedTree = true).captureToImage().asAndroidBitmap()
        // The darkest pixel of the hint's own text is its ink.
        var darkest = Color.White
        for (y in 0 until b.height) for (x in 0 until b.width) {
            val c = Color(b.getPixel(x, y))
            if (c.luminance() < darkest.luminance()) darkest = c
        }
        val ratio = contrast(darkest, surface)
        assertTrue(ratio in 4.5f..6.0f, "the hint is $ratio to 1 on the field: typed text is about 15, a hint wants 4.5 to 6")
    }

    @Test fun theShareOfTimeShowsItsUnit() {
        TestShared.install()
        val core = DebugWorld(scope, online = false).core
        rule.setContent { WhereWattsGoApp(core, Screen.Thing()) }
        rule.onNode(hasContentDescription(D("thing_name"))).performScrollTo().performTextInput("Fridge")
        rule.waitForIdle()
        rule.onNode(hasContentDescription(D("duty_percent"))).performScrollTo()
        CaptureKit.save(rule, "fixes/add-thing-share-of-time")
        rule.onNodeWithText("33%", useUnmergedTree = true).assertExists()
    }
}

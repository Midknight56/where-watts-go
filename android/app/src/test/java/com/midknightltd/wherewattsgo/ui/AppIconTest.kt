package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import com.midknightltd.wherewattsgo.logic.TestShared
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals

// The app icon is the board's: a dark tile (#1E2422), a copper wire from the left edge, and three rising bars (cream,
// cream, copper). The header mark draws that icon as a tile, so a large mark shows the tile colour, the copper wire
// and the copper bar.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class AppIconTest {
    @get:Rule val rule = createComposeRule()

    private fun px(c: Int) = String.format("#%06X", c and 0xFFFFFF)

    @Test fun theMarkIsTheBoardsIcon() {
        TestShared.install()
        rule.setContent { AppMark(size = 200.dp, modifier = Modifier.testTag("mark")) }
        val b = rule.onNodeWithTag("mark").captureToImage().asAndroidBitmap()
        val w = b.width.toFloat()
        // Art coordinates are on a 1024 box; the tile shows all of it.
        fun at(x: Int, y: Int) = px(b.getPixel((w * x / 1024).toInt(), (w * y / 1024).toInt()))
        assertEquals("#1E2422", at(120, 120), "the tile colour")
        assertEquals("#D2753D", at(150, 744), "the copper wire reaches the left side")
        assertEquals("#F7F5F0", at(400, 700), "the first bar is cream")
        assertEquals("#F7F5F0", at(568, 600), "the second bar is cream")
        assertEquals("#D2753D", at(736, 500), "the third bar is copper")
    }
}

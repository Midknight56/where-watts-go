package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.math.abs
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class TourCenterTest {
    @get:Rule val rule = createComposeRule()

    @Before fun setUp() = TestShared.install()

    @Test fun eachCardTitleIsCenteredInTheRoot() {
        val world = DebugWorld(CoroutineScope(SupervisorJob() + Dispatchers.Main))
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = Screen.Tour) }

        for (card in 1..3) {
            val title = rule.onNodeWithText(S("tour.$card.title")).fetchSemanticsNode().boundsInRoot
            val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
            val titleCenter = (title.left + title.right) / 2f
            val rootCenter = (root.left + root.right) / 2f
            assertTrue(
                abs(titleCenter - rootCenter) <= 2f,
                "card $card title center $titleCenter px differs from root center $rootCenter px"
            )
            if (card < 3) rule.onNodeWithText(S("common.next")).performClick()
        }
    }
}
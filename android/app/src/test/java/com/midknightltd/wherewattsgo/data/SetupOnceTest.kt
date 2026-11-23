package com.midknightltd.wherewattsgo.data

import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.ui.Seed
import com.midknightltd.wherewattsgo.ui.WhereWattsGoApp
import com.midknightltd.wherewattsgo.ui.S
import com.midknightltd.wherewattsgo.ui.Screen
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
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class SetupOnceTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun aSecondCreateDuringTheSameWriteIsRefused() {
        val w = DebugWorld(scope, online = false)
        var writes = 0
        w.store.onSave = {
            writes++
            assertFalse(w.core.createWorkspace("Second"))
        }
        assertTrue(w.core.createWorkspace("First"))
        assertFalse(w.core.createWorkspace("Third"))
        assertEquals(1, writes)
        assertEquals("First", w.store.workspace.record?.name)
        assertTrue(w.store.workspace.tourDone)
    }

    @Test fun setupGoesHomeAfterSavingOneWorkspace() {
        val w = DebugWorld(scope, online = false)
        rule.setContent { WhereWattsGoApp(w.core) }
        rule.onNodeWithText(S("common.skip")).performClick()
        rule.onNode(hasSetTextAction()).performTextInput("New workspace")
        rule.onNodeWithText(S("setup.start")).assertIsEnabled().performClick()
        rule.onNodeWithTag("home-screen").assertExists()
        rule.onNodeWithText(S("home.empty")).assertExists()
        assertEquals("New workspace", w.store.workspace.record?.name)
    }

    @Test fun finishingTheTourWithASavedWorkspaceGoesHome() {
        val w = DebugWorld(scope, online = false)
        Seed.workspace(w.core, "Already saved")
        w.core.setTourDone(false)
        rule.setContent { WhereWattsGoApp(w.core, initialScreen = Screen.Tour) }
        rule.onNodeWithText(S("common.skip")).performClick()
        rule.onNodeWithTag("home-screen").assertExists()
        assertEquals("Already saved", w.store.workspace.record?.name)
    }
}

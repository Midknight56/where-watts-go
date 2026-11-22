package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.Shared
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
class NameHintTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() {
        TestShared.install()
        Shared.clear()
    }

    @After fun tearDown() {
        scope.cancel()
        TestShared.install()
        Shared.clear()
    }

    @Test fun showsTheAppHintWhenSet() {
        showSetup("""{"workspace_name_hint":"My job"}""")
        rule.onNodeWithText("My job").assertExists()
    }

    @Test fun showsTheShellHintWhenTheAppSetsNone() {
        showSetup("{}")
        rule.onNodeWithText("Studio").assertExists()
    }

    @Test fun showsTheShellHintWhenTheAppHintIsEmpty() {
        showSetup("""{"workspace_name_hint":""}""")
        rule.onNodeWithText("Studio").assertExists()
    }

    private fun showSetup(appStrings: String) {
        val shellReader = Shared.reader
        Shared.reader = { path -> if (path == "tables/strings.domain.en.json") appStrings else shellReader(path) }
        val core = DebugWorld(scope, online = false).core
        rule.setContent { WhereWattsGoApp(core, Screen.Setup) }
    }
}

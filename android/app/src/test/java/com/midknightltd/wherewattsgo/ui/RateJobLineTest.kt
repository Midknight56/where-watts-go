package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import com.midknightltd.wherewattsgo.data.F6_RATES
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.JobStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

// A sent rate schedule job that waits while there is signal is waiting for the cloud (a busy or slow model): the line
// says "Waiting for the cloud." and keeps "Waiting for a connection." for no signal. Before, Android showed the no
// signal words while Online.
@RunWith(RobolectricTestRunner::class)
class RateJobLineTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun aSentRateJobSaysWaitingForTheCloudOnlineAndWaitingForAConnectionWithNoSignal() {
        val world = DebugWorld(scope, online = true)
        Seed.workspace(world.core)
        val ws = world.core.workspace.value.record!!.id
        runBlocking {
            world.core.env.jobStore.put(CloudJob(id = "rates-1", kind = F6_RATES, status = JobStatus.WAITING, target = ws,
                approved = true, lastError = "server_busy", nextTryAt = Long.MAX_VALUE))
        }
        rule.setContent { WhereWattsGoApp(world.core, Screen.Rates) }
        rule.waitUntil(5_000) { rule.onAllNodesWithText(CLOUD).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(OFFLINE).assertDoesNotExist()
        world.setOnline(false)
        rule.waitUntil(5_000) { rule.onAllNodesWithText(OFFLINE).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(CLOUD).assertDoesNotExist()
    }
}

private const val CLOUD = "Waiting for the cloud."
private const val OFFLINE = "Waiting for a connection."

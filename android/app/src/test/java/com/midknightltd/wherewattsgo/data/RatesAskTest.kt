package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class RatesAskTest {
    @Before fun setUp() = TestShared.install()

    @Test fun offlineNotNowClosesWithoutQueuing() = runTest {
        val core = offlineCore()
        assertTrue(core.cloudOpen())
        val request = async { core.queueRates("Residential rates", "Utility") }
        runCurrent()

        val sheet = assertNotNull(core.sheetFlow.value)
        assertEquals(F6_RATES, sheet.payload.feature)
        assertTrue(core.env.jobStore.all().none { it.kind == F6_RATES })
        sheet.answer.complete(Decision.NOT_NOW)

        assertEquals(RateRequestState.CLOSED, request.await())
        assertTrue(core.env.jobStore.all().none { it.kind == F6_RATES })
    }

    @Test fun offlineSendQueuesOneApprovedJob() = runTest {
        val core = offlineCore()
        assertTrue(core.cloudOpen())
        val request = async { core.queueRates("Residential rates", "Utility") }
        runCurrent()

        val sheet = assertNotNull(core.sheetFlow.value)
        assertEquals(F6_RATES, sheet.payload.feature)
        assertTrue(core.env.jobStore.all().none { it.kind == F6_RATES })
        sheet.answer.complete(Decision.SEND)

        assertEquals(RateRequestState.QUEUED, request.await())
        assertTrue(core.env.jobStore.all().single { it.kind == F6_RATES }.approved)
    }

    @Test fun closedCloudClosesWithoutQueuing() = runTest {
        val core = offlineCore(cloudOpen = false)
        assertTrue(core.cloudHelpPasses())
        assertFalse(core.cloudOpen())
        val request = async { core.queueRates("Residential rates", "Utility") }
        runCurrent()

        assertNull(core.sheetFlow.value)
        assertEquals(RateRequestState.CLOSED, request.await())
        assertTrue(core.env.jobStore.all().none { it.kind == F6_RATES })
    }

    @Test fun startupRemovesOnlyOldUnapprovedRatesJobs() = runTest {
        val core = offlineCore()
        runCurrent()
        core.queue.enqueue(F6_RATES, id = "old-rates", approved = false)
        core.queue.enqueue(F6_RATES, id = "approved-rates", approved = true)
        core.queue.enqueue("other", id = "other-job", approved = false)
        val store = core.env.jobStore
        assertEquals(setOf("old-rates", "approved-rates", "other-job"), store.all().map { it.id }.toSet())

        Core(core.env)
        runCurrent()

        assertEquals(setOf("approved-rates", "other-job"), store.all().map { it.id }.toSet())
    }

    private suspend fun TestScope.offlineCore(cloudOpen: Boolean = true): Core {
        val world = DebugWorld(backgroundScope, online = false)
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        if (cloudOpen) core.config.markFresh()
        return core
    }
}

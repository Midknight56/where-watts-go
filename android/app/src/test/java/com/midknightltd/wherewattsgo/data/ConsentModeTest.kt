package com.midknightltd.wherewattsgo.data

import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.preview.Decision

import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class ConsentModeTest {
    @Before fun setUp() = TestShared.install()

    @Test fun theRegistryStartsEmptyAndCloudBuildsOnlyAfterExplicitSend() = runTest {
        val w = DebugWorld(backgroundScope)
        w.core.start()
        assertTrue(AppFeatures.isEmpty())
        w.core.answerEligibility(true, "US")
        w.core.setCloudHelp(true)
        val call = async { w.core.tryCloud("A test sentence.") }
        runCurrent()
        assertTrue(w.core.router.builtSpecs().isEmpty())
        assertNotNull(w.core.sheetFlow.value).answer.complete(Decision.SEND)
        call.await()
        assertEquals(listOf(Mode.ONLY_IN_CLOUD), w.core.router.builtSpecs().map { it.mode })
    }

}

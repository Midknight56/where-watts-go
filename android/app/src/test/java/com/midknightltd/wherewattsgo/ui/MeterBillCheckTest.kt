package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.wherewattsgo.data.BillRecord
import com.midknightltd.wherewattsgo.data.saveBill
import com.midknightltd.wherewattsgo.data.saveReading
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlin.test.assertEquals
import kotlin.test.assertTrue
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

/** The Meter log offers Bill check once a bill is saved, as on web (judge guide step 9). */
@RunWith(RobolectricTestRunner::class)
class MeterBillCheckTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install() }
    @After fun tearDown() { scope.cancel() }

    private fun open(bills: List<BillRecord>) {
        val world = DebugWorld(scope)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        for (bill in bills) assertTrue(world.core.saveBill(bill))
        assertTrue(world.core.saveReading("2026-10-31", 1000.0, null))
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = Screen.Meter) }
        rule.waitForIdle()
    }

    private fun shown(words: String) = rule.onAllNodes(hasText(words), useUnmergedTree = true).fetchSemanticsNodes().size

    @Test fun theLatestBillIsChecked() {
        open(listOf(BillRecord("bill-1", "2026-09-01", "2026-09-30", 380.0, 14_000, kind = "read"),
            BillRecord("bill-2", "2026-10-01", "2026-10-31", 400.0, 15_000, kind = "estimated")))
        assertEquals(1, shown(D("bill_check_title")))
        rule.judgeTap(D("bill_check_title"), scroll = true)
        rule.waitForIdle()
        assertTrue(shown("The bill says it was estimated.") > 0)
    }

    @Test fun noBillNoButton() {
        open(emptyList())
        assertEquals(0, shown(D("bill_check_title")))
    }
}

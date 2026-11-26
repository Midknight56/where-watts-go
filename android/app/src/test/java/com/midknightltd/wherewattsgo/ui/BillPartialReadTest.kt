package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.F4_BILL
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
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
import org.robolectric.annotation.Config

/**
 * A pasted bill with one field the check refuses used to come back empty, and the person typed everything (a Pixel,
 * 26 Nov 2026). The fields that pass are filled now, and only the refused one stays blank.
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w390dp-h760dp-notnight")
class BillPartialReadTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val line = "Nova Power bill. Service from Oct 1 to Oct 31, 2026. Energy used 412 kWh. Amount due \$68.40."

    @Before fun setUp() { TestShared.install() }
    @After fun tearDown() { scope.cancel() }

    private fun fact(value: String, quote: String) = """{"value":$value,"quote":"$quote"}"""
    private fun answer(start: String, end: String, kwh: String, total: String) =
        """{"period_start":$start,"period_end":$end,"kwh_billed":$kwh,"total_amount":$total,""" +
            """"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"""

    private fun read(answer: String, notice: String) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(F4_BILL, side = "ON_DEVICE", text = answer)), online = false)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = Screen.Bills(add = true)) }
        rule.waitForIdle()
        rule.judgeTap(D("bill_paste"), scroll = true)
        rule.judgeFill(D("bill_paste"), line)
        rule.judgeTap(D("read_bill"), scroll = true)
        rule.waitUntil(5_000) { has(hasText(notice)) }
    }

    private fun has(m: SemanticsMatcher) = rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun filled(value: String) = rule.onAllNodes(hasSetTextAction() and hasText(value)).fetchSemanticsNodes().size

    @Test fun oneRefusedDateLeavesOnlyThatFieldBlank() {
        read(answer(fact("\"2027-10-01\"", "Service from Oct 1"), fact("\"2026-10-31\"", "Oct 31"),
            fact("412", "Energy used 412 kWh"), fact("68.4", "Amount due \$68.40")), D("required_fields"))
        assertTrue(filled("2026-10-31") == 1, "end date")
        assertTrue(filled("412") == 1, "energy")
        assertTrue(filled("68.40") == 1, "total")
        assertTrue(filled("2027-10-01") == 0, "the refused date is not filled")
        assertTrue(has(hasText(S("chip.device"))), "the chip says the phone read it")
    }

    @Test fun aReadWithNothingThatPassesSaysToTypeTheBill() {
        read(answer("null", "null", fact("500", "Energy used 500 kWh"), "null"), D("no_model_bill"))
        assertTrue(filled("500") == 0)
        assertTrue(!has(hasText(S("chip.device"))))
    }
}

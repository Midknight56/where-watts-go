package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.F2_LABEL
import com.midknightltd.wherewattsgo.data.F4_BILL
import com.midknightltd.wherewattsgo.data.saveThing
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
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

/** A whole number stands in its field as one: "600", never "600.0" (a Pixel showed the readings so, 25 Nov 2026). */
@RunWith(RobolectricTestRunner::class)
class WholeNumberTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install() }
    @After fun tearDown() { scope.cancel() }

    private fun open(screen: Screen, answers: List<FakeAnswer> = emptyList(), before: (DebugWorld) -> Unit = {}) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = answers, online = false)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        before(world)
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = screen) }
        rule.waitForIdle()
    }

    private fun count(words: String) = rule.onAllNodes(hasText(words), useUnmergedTree = true).fetchSemanticsNodes().size

    /** Which of the [numbers] stand with a trailing ".0", and which do not stand at all. */
    private fun faults(vararg numbers: String) = numbers.flatMap { number ->
        listOfNotNull("$number.0 shown".takeIf { count("$number.0") > 0 }, "$number missing".takeIf { count(number) == 0 })
    }

    @Test fun aReadBillShowsWholeNumbers() {
        fun fact(value: String, quote: String) = """{"value":$value,"quote":"$quote"}"""
        val line = "From 2026-10-01 To 2026-10-31 Previous reading 600 Current reading 1000 Energy used 400 kWh Total 150.00"
        val answer = """{"period_start":${fact("\"2026-10-01\"", "From 2026-10-01")},"period_end":${fact("\"2026-10-31\"", "To 2026-10-31")},""" +
            """"kwh_billed":${fact("400", "Energy used 400 kWh")},"total_amount":${fact("150", "Total 150.00")},"fixed_charges":null,"reading_kind":null,""" +
            """"prev_reading":${fact("600", "Previous reading 600")},"curr_reading":${fact("1000", "Current reading 1000")}}"""
        open(Screen.Bills(add = true), listOf(FakeAnswer(F4_BILL, side = "ON_DEVICE", text = answer)))
        rule.judgeTap(D("bill_paste"), scroll = true)
        rule.judgeFill(D("bill_paste"), line)
        rule.judgeTap(D("read_bill"), scroll = true)
        rule.waitUntil(5_000) { count(S("chip.device")) > 0 }
        assertEquals(emptyList(), faults("400", "600", "1000"))
    }

    @Test fun aReadLabelFillsWholeNumbers() {
        val answer = """{"watts":{"value":1500.00,"quote":"1500 W"},"volts":{"value":230.0,"quote":"230 V"},"amps":null,"kwh_per_year":null}"""
        open(Screen.Thing(), listOf(FakeAnswer(F2_LABEL, side = "ON_DEVICE", text = answer)))
        rule.judgeTap(D("label_type"), scroll = true)
        rule.judgeFill(D("label_type"), "Kettle 1500 W 230 V")
        rule.judgeTap(D("read_label"), scroll = true)
        rule.waitUntil(5_000) { count(S("chip.device")) > 0 }
        assertEquals(emptyList(), listOf("1500.00", "1500.0", "230.0").filter { count(it) > 0 })
        assertTrue(count("1500") > 0 && count("230") > 0)
    }

    @Test fun aSavedThingOpensWithWholeNumbers() {
        open(Screen.Thing("thing-1", edit = true)) { world ->
            assertTrue(world.core.saveThing(ThingUse("Kettle", 1500.0, 230.0, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        }
        assertEquals(emptyList(), faults("1500", "230", "8", "100"))
    }
}

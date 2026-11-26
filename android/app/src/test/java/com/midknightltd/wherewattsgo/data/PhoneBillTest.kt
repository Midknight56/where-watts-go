package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.*
import kotlin.test.*
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * What a Pixel's model answered for two pasted bills (25 Nov 2026, probe log): on the full one it wrote the money as
 * words in quotes ("150.00"), and the whole bill was refused. A number written that way is read; the quote checks stay.
 */
@RunWith(RobolectricTestRunner::class)
class PhoneBillTest {
    @BeforeTest fun install() = TestShared.install()

    private suspend fun TestScope.world(feature: String, text: String): DebugWorld {
        val w = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, side = "ON_DEVICE", text = text)))
        w.core.start()
        w.setOnline(false)
        return w
    }

    @Test fun thePhonesBillAnswersAreRead() = runTest {
        val cases = TestShared.cases(TestShared.fixture("logic/phone_bills.json"), "cases")
        assertEquals(4, cases.size)
        val faults = cases.mapNotNull { case ->
            val answer = world(F4_BILL, case.str("raw")).core.readBill(case.str("line")).answer
            val bill = answer?.get("bill") as? JsonObject
            fun plain(value: JsonElement?) = (value as? JsonPrimitive)?.takeIf { it !is JsonNull }?.let { it.content.toDoubleOrNull() ?: it.content }
            val wrong = case.obj("expect").filter { (key, value) -> plain(bill?.get(key)) != plain(value) }.keys
            if (bill != null && wrong.isEmpty()) null else "${case.str("name")}: $answer"
        }
        assertEquals(emptyList(), faults)
    }

    private suspend fun TestScope.watts(value: String, line: String): String? {
        val raw = """{"watts":{"value":$value,"quote":"$line"},"volts":null,"amps":null,"kwh_per_year":null}"""
        val facts = world(F2_LABEL, raw).core.readLabel(line).answer?.get("facts") as? JsonObject
        return (facts?.get("watts") as? JsonObject)?.get("value")?.jsonPrimitive?.content
    }

    @Test fun aQuotedNumberWithTheRightUnitIsRead() = runTest {
        assertEquals("1350.5", watts("\"1,350.5\"", "Heater 1,350.5 W"))
        assertNull(watts("\"12,50\"", "Lamp 12,50 W"))
        assertEquals("1500", watts("\"1500 W\"", "Kettle 1500 W"))
        // A number the line does not hold is still refused.
        assertNull(watts("\"900\"", "Kettle 1500 W"))
    }
}

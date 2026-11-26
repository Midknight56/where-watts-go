package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class DeviceAnswerReadersTest {
    private val guard = SchemaGuard { TestShared.dir.resolve("schemas/$it").readText() }

    @Test fun aClockWindowAndANumericRangeAreLeftBlank() {
        val raw = """
            {"items":[
              {"thing_name":"A/C","hours_per_day":"10PM-6AM"},
              {"thing_name":"Fan","hours_per_day":"3 hrs","extra":"ignore"},
              {"thing_name":"Heater","hours_per_day":"2-4 h"},
              {"hours_per_day":"3 hrs"}
            ],"extra":"ignore"}
        """.trimIndent()
        val answer = decodeWattsAnswer(guard, F3_HOURS, raw, Side.DEVICE)
            .checkedHours("A/C 10PM-6AM, Fan 3 hrs", listOf("A/C", "Fan")).answer!!
        assertEquals("""[{"thing_name":"Fan","hours_per_day":3}]""", answer.getValue("matched").toString())
        assertEquals("""["A/C","Heater"]""", answer.getValue("unread").toString())
        assertEquals("[4]", answer.getValue("unread_entries").toString())
        for (window in listOf("10PM-6AM", "9:00-5:00", "0700 to 7 AM")) {
            assertNull(readDeviceValue(F3_HOURS, "/items/0/hours_per_day", window))
        }
    }

    @Test fun anExplicitUnitMustMatchTheField() {
        assertEquals(230.0, readDeviceValue(F2_LABEL, "/volts/value", "230V")?.doubleOrNull)
        assertNull(readDeviceValue(F2_LABEL, "/volts/value", "230 W"))
        assertEquals(1.5, readDeviceValue(F4_BILL, "/kwh_billed/value", "1.5 kWh")?.doubleOrNull)
        assertNull(readDeviceValue(F4_BILL, "/kwh_billed/value", "1.5 W"))
        assertEquals(68.40, readDeviceValue(F4_BILL, "/total_amount/value", "\$68.40")?.doubleOrNull)
        assertNull(readDeviceValue(F3_HOURS, "/items/0/hours_per_day", "90 min"))
        TestShared.install()
        val label = """{"watts":{"value":"1500 W","quote":"Kettle 1500 W"},"volts":null,"amps":null,"kwh_per_year":null}"""
        val checked = decodeWattsAnswer(guard, F2_LABEL, label, Side.DEVICE).checkedLabel("Kettle 1500 W").answer!!
        val watts = checked.getValue("facts").jsonObject.getValue("watts").jsonObject.getValue("value")
        assertEquals("1500", watts.jsonPrimitive.content)
    }

    @Test fun aSecondWritingMustEstablishOneOrderForASlashDate() {
        val raw = """
            {"period_start":{"value":"10/01/2026","quote":"From 10/01/2026"},
             "period_end":null,"kwh_billed":null,"total_amount":null,
             "fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}
        """.trimIndent()
        val texts = listOf("From 10/01/2026", "From 10/01/2026 (October 1, 2026)",
            "From 10/01/2026 (October 1, 2026 or January 10, 2026)")
        val dates = texts.map { source ->
            decodeWattsAnswer(guard, F4_BILL, raw, Side.DEVICE, billText = source)
                .checkedBill(source, photo = false).answer!!.getValue("partial").jsonObject.getValue("period_start")
        }
        assertEquals(listOf(JsonNull, JsonPrimitive("2026-10-01"), JsonNull), dates)
    }
}

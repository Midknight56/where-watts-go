package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

class DeviceAnswerReadersTest {
    private val guard = SchemaGuard { TestShared.dir.resolve("schemas/$it").readText() }

    @Before fun installSharedRules() {
        TestShared.install()
    }

    @Test fun recordedUnsupportedHoursAreAsked() {
        val ids = setOf("wwg-hours-b01", "wwg-hours-b03")
        val rows = phoneBank("hours").filter { it.getValue("id").jsonPrimitive.content in ids }
        assertEquals(ids.size, rows.size)
        for (row in rows) {
            val input = row.getValue("input").jsonObject
            val names = input.getValue("names").jsonArray.map { it.jsonPrimitive.content }
            val line = input.getValue("line").jsonPrimitive.content
            val answer = decodeWattsAnswer(guard, F3_HOURS, row.raw(), Side.DEVICE).checkedHours(line, names)
            assertEquals(row.getValue("expect"), answer.answer)
        }
    }

    @Test fun recordedPaymentDateIsBlank() {
        val row = phoneBank("billphoto").single { it.getValue("id").jsonPrimitive.content == "wwg-billphoto-b04" }
        val answer = decodeWattsAnswer(guard, F4_BILL, row.raw(), Side.DEVICE).checkedBill("", photo = true)
        assertEquals(row.getValue("expect"), answer.answer)
    }

    private fun phoneBank(read: String) =
        Json.parseToJsonElement(TestShared.dir.resolve("fixtures/phone-bank/$read.json").readText())
            .jsonArray.map { it.jsonObject }

    private fun JsonObject.raw() = getValue("raw").jsonArray.single().jsonPrimitive.content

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

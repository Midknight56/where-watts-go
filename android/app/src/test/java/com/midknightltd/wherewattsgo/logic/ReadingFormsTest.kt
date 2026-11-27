package com.midknightltd.wherewattsgo.logic

import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.wherewattsgo.data.*
import kotlinx.serialization.json.*
import kotlin.test.*

class ReadingFormsTest {
    private val guard = SchemaGuard { TestShared.dir.resolve("schemas/$it").readText(Charsets.UTF_8) }

    @BeforeTest fun installRules() = TestShared.install()

    private fun billField(field: String, words: String, quote: String): JsonElement {
        val raw = buildJsonObject {
            for (key in billFields) put(key, JsonNull)
            put(field, buildJsonObject {
                put("value", words)
                put("quote", quote)
            })
        }
        return decodeWattsAnswer(guard, F4_BILL, raw.toString(), Side.DEVICE)
            .checkedBill(quote, photo = false).answer!!.getValue("partial").jsonObject.getValue(field)
    }

    @Test fun decimalCommaInMoney() {
        assertEquals(JsonPrimitive(7122), billField("total_amount", "71,22 $", "Total 71,22 $"))
        assertEquals(JsonPrimitive(5817), billField("total_amount", "58,17", "Montant 58,17 $"))
    }

    @Test fun currencyPrefixAndCommaThousands() {
        assertEquals(JsonPrimitive(120455), billField("total_amount", "1,204.55", "$1,204.55"))
        for (prefix in listOf("CA", "US", "C")) {
            val words = "${prefix}$1,204.55"
            assertEquals(JsonPrimitive(120455), billField("total_amount", words, "Amount due $words"))
        }
    }

    private fun hours(words: String, line: String): JsonObject {
        val names = listOf("Fan", "Light")
        val raw = """{"items":[{"thing_name":"Fan","hours_per_day":"$words"}]}"""
        return decodeWattsAnswer(guard, F3_HOURS, raw, Side.DEVICE, hoursSource = HoursSource(line, names))
            .checkedHours(line, names).answer!!
    }

    @Test fun minutesNeedTheSameMinutesForTheSameThing() {
        for ((words, expected) in listOf("90 min" to 1.5, "90 minutes" to 1.5, "45 mins" to 0.75)) {
            val matched = hours(words, "fan $words, light 12 hours/day").getValue("matched").jsonArray
            assertEquals(expected, matched.single().jsonObject.number("hours_per_day"))
            for (line in listOf("fan 12 hours/day, light $words", "fan 12 min", "fan $expected hours")) {
                assertTrue(hours(words, line).getValue("matched").jsonArray.isEmpty())
            }
        }
    }

    @Test fun aRangeStaysUnread() {
        assertEquals(JsonArray(listOf(JsonPrimitive("Fan"))), hours("5-6 hours", "fan 5-6 hours")["unread"])
        assertEquals(JsonArray(listOf(JsonPrimitive("Fan"))), hours("6 min", "fan 5-6 min")["unread"])
    }

    @Test fun spaceThousandsNeedsACompleteGroupAndContext() {
        val quote = "TOTAL kWh: 1 015"
        assertEquals(JsonPrimitive(1015), billField("kwh_billed", "1015", quote))
        assertEquals(JsonPrimitive(1015), billField("kwh_billed", "1 015", quote))
        assertFalse(quotesNumber(quote, 15.0, "015"))
        assertEquals(JsonPrimitive(4000000), billField("total_amount", "40 000 $", "40 000 $"))
        assertFalse(quotesNumber("2 15 kWh", 215.0, "2 15 kWh"))
        assertFalse(quotesNumber("1 015 kWh", 1015.0, "1 015 kWh"))
    }

    @Test fun aVoltageRangeStaysRefused() {
        val raw = """{"watts":{"value":"2200","quote":"2200W"},
            "volts":{"value":"220-240","quote":"220-240V"},"amps":null,"kwh_per_year":null}"""
        val result = decodeWattsAnswer(guard, F2_LABEL, raw, Side.DEVICE)
            .checkedLabel("Model 2200W 220-240V").answer!!
        assertEquals(JsonArray(listOf(JsonPrimitive("volts"))), result["refused"])
    }
}

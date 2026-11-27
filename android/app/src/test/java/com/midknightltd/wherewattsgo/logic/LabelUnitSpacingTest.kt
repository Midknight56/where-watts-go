package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class LabelUnitSpacingTest {
    private fun fact(value: Number, quote: String) = buildJsonObject {
        put("value", JsonPrimitive(value))
        put("quote", quote)
    }

    @Test fun keepsTheSourceQuotesInBothDirections() {
        for (spaced in listOf(false, true)) {
            val sourceGap = if (spaced) " " else ""
            val phoneGap = if (spaced) "" else " "
            val answer = JsonObject(mapOf("watts" to fact(60, "60${phoneGap}W"), "volts" to fact(230, "230${phoneGap}V")))
            val result = checkLabel("Rated 60${sourceGap}W 230${sourceGap}V", answer)
            assertEquals(fact(60, "60${sourceGap}W"), result.obj("facts")["watts"])
            assertEquals(fact(230, "230${sourceGap}V"), result.obj("facts")["volts"])
            assertEquals(JsonArray(emptyList()), result["refused"])
        }
    }

    @Test fun acceptsEachUnitInTheCaseWritten() {
        for (unit in listOf("w", "v", "A", "KWh", "hZ", "Ma")) {
            val answer = JsonObject(mapOf("watts" to fact(60.5, "Rated +60.5 $unit")))
            val result = checkLabel("Rated +60.5$unit", answer)
            assertEquals(fact(60.5, "Rated +60.5$unit"), result.obj("facts")["watts"])
        }
    }

    @Test fun refusesOtherChanges() {
        for ((text, quote, value) in listOf(
            Triple("60W", "60  W", 60),
            Triple("60W", "6 0W", 60),
            Triple("60W", "60\tW", 60),
            Triple("60W", "60\u00a0W", 60),
            Triple("60W", "60 w", 60),
            Triple("60W", "+60 W", 60),
            Triple("160W", "60 W", 60),
            Triple("60W", "60 W", 61),
            Triple("60Watts", "60 W", 60),
            Triple("60J", "60 J", 60),
            Triple("Rated 60W", "Rated  60 W", 60),
        )) {
            val result = checkLabel(text, JsonObject(mapOf("watts" to fact(value, quote))))
            assertEquals(JsonArray(listOf(JsonPrimitive("watts"))), result["refused"], "$text / $quote / $value")
        }
    }

    @Test fun leavesTheVoltageRangeUnread() {
        for (volts in listOf(fact(220, "2200W"), fact(240, "240 V"))) {
            val answer = JsonObject(mapOf("watts" to fact(2200, "2200W"), "volts" to volts))
            val result = checkLabel("Model 2200W 220-240V", answer)
            assertEquals(JsonArray(listOf(JsonPrimitive("volts"))), result["refused"])
        }
    }

    @Test fun leavesAnUnansweredLabelWithTwoWattRatingsBlank() {
        val result = checkLabel("Fan 45 W. Lamp 9 W.", JsonObject(emptyMap()))
        assertEquals(JsonObject(labelFields.associateWith { JsonNull }), result["facts"])
        assertEquals(JsonArray(emptyList()), result["refused"])
    }

    @Test fun keepsTheQuoteCheckStrictForBillsAndRates() {
        assertFalse(exactQuote("Total 60kWh", "60 kWh"))
        assertFalse(quotesNumber("Total 60kWh", 60.0, "60 kWh"))
    }
}

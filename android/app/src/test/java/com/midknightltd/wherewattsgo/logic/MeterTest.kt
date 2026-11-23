package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class MeterTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun meterFixturesAndDailyLimit() {
        for (case in rows("ai/f5_meter.json")) {
            val last = (case["last"] as? JsonObject)?.let { Reading(it.str("at"), it.num("value")) }
            assertEquals(case["expect"], checkMeter(case.obj("answer").str("digits"), case.str("at"), last), case.str("name"))
        }
        val last = Reading("2026-10-01", 1000.0)
        assertEquals("check the reading", meterUse(Reading("2026-10-03", 1401.0), last).str("flag"))
        assertEquals(JsonNull, meterUse(Reading("2026-10-03", 1400.0), last)["flag"])
    }

    @Test fun estimatedBillBothWays() {
        val end = "2026-10-31"
        assertEquals(EstimatedBill(true, true, false), checkEstimatedBill(end, "estimated", null, null))
        assertEquals(EstimatedBill(true, false, true), checkEstimatedBill(end, "read", 1000.0, Reading(end, 1021.0)))
        assertEquals(EstimatedBill(false, false, false), checkEstimatedBill(end, "read", 1000.0, Reading(end, 1020.0)))
        assertFalse(checkEstimatedBill(end, "read", 1000.0, Reading("2026-10-30", 1021.0)).estimated)
    }

    @Test fun rateQuotes() {
        for (case in rows("ai/f6_rates.json")) {
            assertEquals(case["expect"], checkRateCards(case.str("schedule"), case.obj("answer").getValue("cards").jsonArray))
        }
    }
}

package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class BillFixtureTest {
    @Test fun billFieldsNeedEvidenceOnDevice() {
        TestShared.install()
        for (case in TestShared.cases(TestShared.fixture("logic/device_reads.json"), "bills")) {
            val start = case.obj("start")
            val end = case.obj("end")
            val fixed = case["fixed"] as? JsonObject
            val source = listOfNotNull(start.str("quote"), end.str("quote"), fixed?.str("quote")).joinToString("\n")
            val answer = buildJsonObject {
                put("period_start", start)
                put("period_end", end)
                if (fixed != null) put("fixed_charges", fixed)
            }
            assertEquals(JsonArray(emptyList()), checkBill(source, answer)["refused"], case.str("name"))
            assertEquals(case["refused"], checkBill(source, answer, onDevice = true)["refused"], case.str("name"))
        }
    }

    @Test fun allBills() {
        val cases = rows("ai/f4_bills.json")
        assertEquals(25, cases.size)
        for (case in cases) {
            assertEquals(case["expect"], checkBill(case.str("text"), case.obj("answer")), case.str("name"))
        }
    }
}

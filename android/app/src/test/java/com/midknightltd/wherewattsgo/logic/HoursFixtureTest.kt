package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class HoursFixtureTest {
    @Test fun allLines() {
        val cases = rows("ai/f3_lines.json")
        assertEquals(30, cases.size)
        for (case in cases) {
            assertEquals(case["expect_case_insensitive"] ?: case["expect"], matchHours(case.obj("answer").getValue("items").jsonArray,
                case.getValue("names").jsonArray.map { it.jsonPrimitive.content }), case.str("name"))
        }
    }
}

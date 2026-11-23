package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class LabelFixtureTest {
    @Test fun allLabels() {
        val cases = rows("ai/f2_labels.json")
        assertEquals(40, cases.size)
        for (case in cases) {
            assertEquals(case["expect"], checkLabel(case.str("text"), case.obj("answer")), case.str("name"))
        }
    }

    @Test fun mismatchedAndMissingNumbers() {
        val answer = Json.parseToJsonElement("""{"watts":{"value":1000,"quote":"1000 W"},"volts":{"value":120,"quote":"120 V"},"amps":{"value":10,"quote":"10 A"}}""").jsonObject
        assertEquals("check the label", checkLabel("1000 W 120 V 10 A", answer).str("flag"))
        assertEquals(JsonNull, checkLabel("21000 W 120 V 10 A", answer).obj("facts")["watts"])
    }
}

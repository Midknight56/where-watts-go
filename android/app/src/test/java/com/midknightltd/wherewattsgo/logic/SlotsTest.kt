package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class SlotsTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun fixturesFillOnlyFromCode() {
        for (case in rows("ai/f7_cuts.json")) {
            val cut = case.obj("answer").getValue("cuts").jsonArray.single().jsonObject
            val names = case.getValue("names").jsonArray.map { it.jsonPrimitive.content }
            assertEquals(case["expect"], fillCut(cut.str("thing_name"), cut.str("text"), names,
                Savings.from(case.obj("saving")), "USD"), case.str("name"))
        }
        for (case in rows("ai/f8_note.json")) {
            val answer = case.obj("answer")
            assertEquals(case["expect"], fillNote(answer.str("subject"), answer.str("body"),
                case.obj("values").mapValues { it.value.jsonPrimitive.content }), case.str("name"))
        }
    }

    @Test fun digitsAndMissingSlotsBlockExport() {
        assertEquals("digits", fillNote("Bill ٥", "Hello", emptyMap()).str("reason"))
        assertEquals("slots", fillNote("Bill", "{{NAME}}", mapOf("NAME" to "A")).str("reason"))
        assertEquals("digits", fillCut("Fan", "Save 5", listOf("Fan"), Savings(1.0, null, 1.0, 2.0), "USD").str("reason"))
    }
}

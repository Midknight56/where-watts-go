package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.*
import kotlin.test.*

/** "All day", "24/7" and "always on" are 24 hours. The phone's model gave 1 for "fridge runs all day" (25 Nov 2026). */
class HoursAllDayTest {
    @Test fun deviceHoursNeedEvidence() {
        TestShared.install()
        for (case in TestShared.cases(TestShared.fixture("logic/device_reads.json"), "hours")) {
            val items = case.getValue("items").jsonArray
            val names = items.map { it.jsonObject.str("thing_name") }
            val guessed = deviceHoursGuesses(case.str("line"), names, items).map { it.str("thing_name") }
            val want = case.getValue("guessed").jsonArray.map { it.jsonPrimitive.content }
            assertEquals(want, guessed, case.str("name"))
        }
    }

    @Test fun thingsWithNoHoursAreNamed() {
        val cases = TestShared.cases(TestShared.fixture("logic/hours_all_day.json"), "unread")
        assertEquals(9, cases.size)
        val faults = cases.mapNotNull { case ->
            fun words(key: String) = case.getValue(key).jsonArray.map { it.jsonPrimitive.content }
            val got = unreadThings(case.str("line"), words("names"), case.getValue("items").jsonArray)
            if (got == words("unread")) null else "${case.str("name")}: $got"
        }
        assertEquals(emptyList(), faults)
    }

    @Test fun allNightTakesNoGuess() {
        val cases = TestShared.cases(TestShared.fixture("logic/hours_all_day.json"), "night")
        assertEquals(12, cases.size)
        val faults = cases.mapNotNull { case ->
            val line = case.str("line")
            val names = case.getValue("names").jsonArray.map { it.jsonPrimitive.content }
            val said = allDayHours(line, names, case.getValue("items").jsonArray)
            val refused = nightGuesses(line, names, said)
            fun plain(items: List<JsonElement>) = items.map { it.jsonObject.str("thing_name") to it.jsonObject.num("hours_per_day") }
            val got = refused.map { it.jsonObject.str("thing_name") } to plain(said.filterNot { it in refused })
            val want = case.getValue("guessed").jsonArray.map { it.jsonPrimitive.content } to plain(case.getValue("kept").jsonArray)
            if (got == want) null else "${case.str("name")}: $got"
        }
        assertEquals(emptyList(), faults)
    }

    @Test fun allDayLines() {
        val cases = rows("logic/hours_all_day.json")
        assertEquals(13, cases.size)
        val faults = cases.mapNotNull { case ->
            val got = allDayHours(case.str("line"), case.getValue("names").jsonArray.map { it.jsonPrimitive.content },
                case.getValue("items").jsonArray)
            val want = case.getValue("expect").jsonArray
            fun plain(items: JsonArray) = items.map { it.jsonObject.str("thing_name") to it.jsonObject.num("hours_per_day") }
            if (plain(got) == plain(want)) null else "${case.str("name")}: ${plain(got)}"
        }
        assertEquals(emptyList(), faults)
    }
}

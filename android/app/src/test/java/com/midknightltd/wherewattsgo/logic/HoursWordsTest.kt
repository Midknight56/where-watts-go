package com.midknightltd.wherewattsgo.logic

import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.wherewattsgo.data.F3_HOURS
import com.midknightltd.wherewattsgo.data.HoursSource
import com.midknightltd.wherewattsgo.data.checkedHours
import com.midknightltd.wherewattsgo.data.decodeWattsAnswer
import kotlinx.serialization.json.*
import kotlin.test.*

class HoursWordsTest {
    private val names = listOf("Fridge", "TV", "A/C", "Fan", "Kettle")
    private val guard = SchemaGuard { TestShared.dir.resolve("schemas/$it").readText(Charsets.UTF_8) }

    @BeforeTest fun installRules() = TestShared.install()

    private fun row(name: String, hours: JsonPrimitive) = buildJsonObject {
        put("thing_name", name)
        put("hours_per_day", hours)
    }

    private fun read(line: String, vararg items: JsonObject): JsonObject {
        val raw = buildJsonObject { put("items", JsonArray(items.toList())) }
        return decodeWattsAnswer(guard, F3_HOURS, raw.toString(), Side.DEVICE, hoursSource = HoursSource(line, names))
            .checkedHours(line, names).answer!!
    }

    private fun JsonObject.rows(key: String) = getValue(key).jsonArray.map { it.jsonObject }
    private fun JsonObject.unread() = getValue("unread").jsonArray.map { it.jsonPrimitive.content }

    @Test fun readsWordsForTheApplianceWithTheSameAmountAndUnit() {
        val line = "kettle five minutes, tv two hours"
        val result = read(line, row("Kettle", JsonPrimitive("five minutes")), row("TV", JsonPrimitive("two hours")))
        val matched = result.rows("matched").associate { it.word("thing_name")!! to it.number("hours_per_day")!! }
        assertEquals(mapOf("Kettle" to 5.0 / 60, "TV" to 2.0), matched)
        assertTrue(result.unread().isEmpty())
        assertEquals(listOf("TV", "Kettle"), read(line,
            row("Kettle", JsonPrimitive("two hours")), row("TV", JsonPrimitive("five minutes"))).unread())
        assertEquals(listOf("Kettle"), read("kettle 5 minutes", row("Kettle", JsonPrimitive("five minutes"))).unread())
    }

    @Test fun readsTheBoundsWithAUnit() {
        for ((words, hours) in listOf("one hour" to 1.0, "twenty four hours" to 24.0, "twenty-four hours" to 24.0)) {
            val result = read("fridge $words", row("Fridge", JsonPrimitive(words)))
            assertEquals(hours, result.rows("matched").single().number("hours_per_day"))
        }
    }

    @Test fun usesTheListNamesForWholeUppercaseNames() {
        val result = read("FRIDGE 24 HRS FAN 6 HRS",
            row("FRIDGE", JsonPrimitive("24 HRS")), row("FAN", JsonPrimitive("6 HRS")))
        assertEquals(listOf("Fridge", "Fan"), result.rows("matched").map { it.word("thing_name") })
        assertEquals(listOf(24.0, 6.0), result.rows("matched").map { it.number("hours_per_day") })
        assertTrue(result.rows("pick").isEmpty())
        assertTrue(result.unread().isEmpty())
        assertTrue(matchHours(JsonArray(listOf(row("AC", JsonPrimitive(3)), row("frid", JsonPrimitive(24)))), names)
            .rows("matched").isEmpty())
    }

    @Test fun leavesMisspellingsLargerNumbersBareNumbersAndRangesUnread() {
        for (words in listOf("tree hours", "twenty-five hours", "twenty five hours", "five", "5-6 hours")) {
            assertEquals(listOf("Fan"), read("fan $words", row("Fan", JsonPrimitive(words))).unread())
        }
        assertEquals(listOf("Fan"), read("fan twenty five hours", row("Fan", JsonPrimitive("five hours"))).unread())
    }

    @Test fun leavesTheUnlistedNameWithUnreadHours() {
        assertEquals(listOf("ventilador"), read("ventilador 5 horas", row("ventilador", JsonPrimitive("5 horas"))).unread())
    }

    @Test fun refusesConflictingTvHours() {
        val items = arrayOf(row("TV", JsonPrimitive(2)), row("TV", JsonPrimitive(6)))
        val result = read("TV 2 hours. No, TV 6 hours.", *items)
        assertEquals(items.toList(), result.rows("refused"))
        assertEquals(listOf("TV"), result.unread())
        assertTrue(result.rows("matched").isEmpty())
    }
}

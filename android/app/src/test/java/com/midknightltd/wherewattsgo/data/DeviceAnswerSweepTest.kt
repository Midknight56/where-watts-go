package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.guard.SchemaGuard
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

@RunWith(Parameterized::class)
class DeviceAnswerSweepTest(private val id: String, private val row: JsonObject) {
    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun cases() = TestShared.cases(TestShared.fixture("device-answer-sweep.json"), "cases")
            .map { arrayOf(it.word("id"), it) }
    }

    private val guard = SchemaGuard { TestShared.dir.resolve("schemas/$it").readText() }
    private val test = row.word("read")
    private val feature = when (test) {
        "label" -> F2_LABEL
        "hours" -> F3_HOURS
        else -> F4_BILL
    }
    private val args = row.getValue("args").jsonObject
    private val raw = row.word("raw")!!

    @Test fun keepsCheckedValuesAndReportsOmissions() {
        TestShared.install()
        val text = args.word("text").orEmpty()
        val hoursSource = if (test == "hours") HoursSource(args.word("line")!!,
            args.getValue("names").jsonArray.map { it.jsonPrimitive.content }) else null
        val decoded = decodeWattsAnswer(guard, feature, raw, Side.DEVICE, billText = text, hoursSource = hoursSource)
        assertEquals(id, Side.DEVICE, decoded.side)
        val expected = row.getValue("expected").jsonObject
        val values = expected.getValue("values").jsonObject
        val blank = (expected["blank"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content }
        val result = when (test) {
            "label" -> decoded.checkedLabel(text).answer!!
            "hours" -> checkNotNull(hoursSource).let { decoded.checkedHours(it.line, it.names) }.answer!!
            else -> decoded.checkedBill(text, photo = test == "billphoto").answer!!
        }
        val got = when (test) {
            "label" -> JsonObject(result.getValue("facts").jsonObject.mapValues { (_, fact) ->
                (fact as? JsonObject)?.getValue("value") ?: JsonNull
            })
            "hours" -> JsonObject(result.getValue("matched").jsonArray.associate {
                it.jsonObject.word("thing_name")!! to it.jsonObject.getValue("hours_per_day")
            })
            else -> (result["bill"] ?: result.getValue("partial")).jsonObject
        }
        fun comparable(value: JsonElement?) = (value as? JsonPrimitive)?.takeUnless { it is JsonNull }
            ?.let { if (it.isString) it.content else it.doubleOrNull }
        for ((key, value) in values) assertEquals(key, comparable(value), comparable(got[key]))
        if (test == "hours") {
            assertEquals(values.keys, got.keys)
            val asked = result.getValue("unread").jsonArray.map { it.jsonPrimitive.content }
            assertTrue(asked.containsAll(blank))
        } else {
            for (key in blank) {
                if (key == "reading_kind") assertNull(got.getValue("quotes").jsonObject[key])
                else assertNull(key, comparable(got[key]))
            }
            val refused = result.getValue("refused").jsonArray.map { it.jsonPrimitive.content }
            assertTrue(refused.containsAll(blank))
            if (test != "label") {
                val hasFields = got.getValue("quotes").jsonObject.isNotEmpty()
                val notice = "required_fields".takeIf { blank.isNotEmpty() }
                assertEquals(notice, billReadNotice(result, hasFields, "bill" in result,
                    omittedFields(decoded.leftOut, billFields).isNotEmpty()))
            }
        }
    }

    @Test fun cloudStillRefusesTheSameShape() {
        assertNull(decodeWattsAnswer(guard, feature, raw, Side.CLOUD).answer)
    }
}

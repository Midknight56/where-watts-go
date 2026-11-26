package com.midknightltd.wherewattsgo.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.*
import com.midknightltd.wherewattsgo.ui.Seed
import kotlin.test.*
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * The phone model repeats a JSON schema it is shown in place of answering (Pixel probe, 25 Nov 2026). The phone's
 * prompt shows one example and its answer, never the schema, and an answer that repeats the example is refused.
 */
@RunWith(RobolectricTestRunner::class)
class DevicePromptTest {
    @BeforeTest fun install() = TestShared.install()

    /** [read] gives what the app took from the model, or null when it took nothing; [wanted] is in it for a good answer. */
    private class Case(val feature: String, val good: String, val input: String?, val wanted: String, val read: suspend DebugWorld.() -> String?)

    private fun picture() = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
    private fun fact(value: String, quote: String) = """{"value":$value,"quote":"$quote"}"""
    private val cutLine = "Start with the Fridge."
    private val noteRequest = "Could you please check the estimated reading on my bill?"
    private val billText = "From 2026-10-01 To 2026-10-31 Energy used 400 kWh Total 150.00"

    private val cases = listOf(
        Case(F1_LABEL_TEXT, """{"text":"Model X 150 W"}""", null, "Model X 150 W") {
            core.readLabelPhoto(picture(), ByteArray(8)).answer?.toString()
        },
        Case(F2_LABEL, """{"watts":{"value":7.5,"quote":"Lamp rated 7.5 W"},"volts":null,"amps":null,"kwh_per_year":null}""", "Lamp rated 7.5 W", "7.5") {
            core.readLabel("Lamp rated 7.5 W").answer?.toString()
        },
        Case(F3_HOURS, """{"items":[{"thing_name":"Fridge","hours_per_day":10}]}""", "the fridge runs 10 hours", "Fridge") {
            core.readHours("the fridge runs 10 hours", listOf("Fridge")).answer?.toString()
        },
        Case(
            F4_BILL,
            """{"period_start":${fact("\"2026-10-01\"", "From 2026-10-01")},"period_end":${fact("\"2026-10-31\"", "To 2026-10-31")},""" +
                """"kwh_billed":${fact("400", "Energy used 400 kWh")},"total_amount":${fact("150", "Total 150.00")},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}""",
            billText, "\"ok\":true",
        ) { core.readBill(billText).answer?.toString() },
        Case(F5_METER, """{"digits":"1000","unit":"kWh","meter_number":""}""", null, "\"ok\":true") {
            core.readMeter(picture(), ByteArray(8), "2026-10-31").answer?.toString()
        },
        Case(F7_CUTS, """{"cuts":[{"thing_name":"Fridge","text":"$cutLine"}]}""", "Fridge", cutLine) {
            Seed.workspace(core)
            core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null)
            core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000))
            core.writeCuts()?.text
        },
        Case(F8_NOTE, """{"subject":"Bill check","body":"$noteRequest"}""", "estimated", noteRequest) {
            core.writeNote("estimated").takeIf { it.side != null }?.body
        },
    )

    private suspend fun TestScope.world(vararg answers: FakeAnswer): DebugWorld {
        val w = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true), answers = answers.toList())
        w.core.start()
        w.setOnline(false)
        return w
    }

    /** A phone model that repeats the schema whenever the prompt shows one, and answers well when it does not. */
    private suspend fun TestScope.echoing(case: Case): DebugWorld = world(
        FakeAnswer(case.feature, match = "\"additionalProperties\"", side = "ON_DEVICE",
            text = Shared.text("schemas/" + schemaPath(case.feature))),
        FakeAnswer(case.feature, side = "ON_DEVICE", text = case.good),
    )

    private fun schemaPath(feature: String) = if (feature == F5_METER) DEVICE_METER_SCHEMA else "ai/$feature.schema.json"

    private fun exampleAnswer(prompt: String): String? =
        prompt.lineSequence().firstOrNull { it.startsWith("Example answer: ") }?.removePrefix("Example answer: ")?.trim()

    @Test fun everyPhoneReadAnswersAPhoneThatRepeatsSchemas() = runTest {
        val failed = cases.filterNot { case -> case.read(echoing(case))?.contains(case.wanted) == true }.map { it.feature }
        assertEquals(emptyList(), failed)
    }

    @Test fun everyPhonePromptShowsOneGoodExampleAndNoSchema() = runTest {
        val faults = mutableListOf<String>()
        for (case in cases) {
            val w = echoing(case)
            case.read(w)
            val prompt = w.engine.calls.first { it.spec.feature == case.feature }.prompt
            if ("additionalProperties" in prompt || "\$schema" in prompt) faults += "${case.feature}: shows the schema"
            val example = exampleAnswer(prompt)
            val shaped = example?.let { runCatching { Json.parseToJsonElement(it) }.getOrNull() }
            if (shaped == null) faults += "${case.feature}: no example answer line"
            else if (!w.core.guard.check(schemaPath(case.feature), shaped).ok) faults += "${case.feature}: the example breaks the schema"
            // The person's own words come after the example, so the model answers them and not the example.
            if (case.input != null && prompt.lastIndexOf(case.input) < prompt.indexOf("Example answer: ")) {
                faults += "${case.feature}: the input is not after the example"
            }
        }
        assertEquals(emptyList(), faults)
    }

    @Test fun anAnswerThatRepeatsTheExampleIsRefused() = runTest {
        val faults = mutableListOf<String>()
        for (case in cases) {
            val first = echoing(case)
            case.read(first)
            val example = exampleAnswer(first.engine.calls.first { it.spec.feature == case.feature }.prompt)
            if (example == null) { faults += "${case.feature}: no example"; continue }
            val w = world(FakeAnswer(case.feature, side = "ON_DEVICE", text = example))
            if (case.read(w) != null) faults += "${case.feature}: the example was taken as an answer"
        }
        assertEquals(emptyList(), faults)
    }

    @Test fun theCutAndNoteExamplesPassTheSentenceChecks() {
        val cut = deviceExamples.getValue(F7_CUTS).answer.getValue("cuts").jsonArray.single().jsonObject
        assertTrue(checkCutTip(cut.getValue("thing_name").jsonPrimitive.content,
            cut.getValue("text").jsonPrimitive.content, listOf("Jade kiln")))
        val note = deviceExamples.getValue(F8_NOTE).answer.getValue("body").jsonPrimitive.content
        assertTrue(checkNoteRequest(note, "readings_differ"))
    }

    @Test fun theCloudPromptHasNoExample() = runTest {
        for (case in cases) assertFalse("Example answer: " in wattsPrompt(case.feature).text, case.feature)
    }

    @Test fun everyPhoneReadIsCappedAndNoCloudModelGetsATemperature() = runTest {
        val w = world()
        val faults = cases.map { it.feature }.filter { id ->
            val feature = w.core.router.feature(id)
            // The Gemini 3 guide asks for the default temperature; only the phone only bill read sets 0.
            val temperature = if (id == F4_BILL) 0f else null
            feature.temperature != temperature || (feature.deviceAnswerTokens ?: 0) !in 1..600
        }
        assertEquals(emptyList(), faults)
    }

    /**
     * What the phone's model answered on a Pixel (25 Nov 2026), per label: after an example that showed only watts it
     * wrote the numbers as words in quotes, which the shape refuses; after an example with watts, volts and amps it
     * wrote numbers.
     */
    private class PixelLabel(val label: String, val values: List<String?>, val oneValue: String, val threeValues: String)

    private val pixelLabels = listOf(
        PixelLabel("Kettle 1500 W 230 V", listOf("1500", "230", null),
            oneValue = """```json
{
"watts": {
"value": "1500",
"quote": "1500 W"
},
"volts": {
"value": "230",
"quote": "230 V"
},
"amps": null,
"kwh_per_year": null
}
```""",
            threeValues = """```json
{
"watts": {
"value": 1500,
"quote": "1500 W"
},
"volts": {
"value": 230,
"quote": "230 V"
},
"amps": null,
"kwh_per_year": null
}
```"""),
        PixelLabel("Space heater Model HX2 1500W 120V 12.5A", listOf("1500", "120", "12.5"),
            oneValue = """```json
{
"watts": {
"value": "1500",
"quote": "1500W"
},
"volts": {
"value": "120",
"quote": "120V"
},
"amps": {
"value": "12.5",
"quote": "12.5A"
},
"kwh_per_year": null
}
```""",
            threeValues = """```json
{
  "watts": {
    "value": 1500,
    "quote": "1500W"
  },
  "volts": {
    "value": 120,
    "quote": "120V"
  },
  "amps": {
    "value": 12.5,
    "quote": "12.5A"
  },
  "kwh_per_year": null
}
```"""),
        PixelLabel("Lamp rated 7.5 W", listOf("7.5", null, null),
            oneValue = """```json
{
"watts": {
"value":7.5,
"quote": "Lamp rated 7.5 W"
},
"volts": null,
"amps": null,
"kwh_per_year": null
}
```""",
            threeValues = """```json
{
"watts": {
"value": 7.5,
"quote": "7.5 W"
},
"volts": null,
"amps": null,
"kwh_per_year": null
}
```"""),
    )

    @Test fun theLabelsThePhoneReadWronglyAreRead() = runTest {
        val read = pixelLabels.map { case ->
            val w = world(
                FakeAnswer(F2_LABEL, match = "\"volts\":{\"value\"", side = "ON_DEVICE", text = case.threeValues),
                FakeAnswer(F2_LABEL, side = "ON_DEVICE", text = case.oneValue),
            )
            val facts = w.core.readLabel(case.label).answer?.get("facts") as? JsonObject
            listOf("watts", "volts", "amps").map { (facts?.get(it) as? JsonObject)?.get("value")?.jsonPrimitive?.content }
        }
        assertEquals(pixelLabels.map { it.values }, read)
    }

    /**
     * On the same Pixel a label with a yearly figure was refused while the example left that field empty. Its answer was
     * not logged, so the phone's side here is built on the logged pattern: a field the example does not show comes back
     * as words in quotes.
     */
    @Test fun aLabelWithAYearlyFigureIsRead() = runTest {
        fun answer(kwh: String) = """{"watts":null,"volts":{"value":120,"quote":"120 V"},"amps":null,"kwh_per_year":{"value":$kwh,"quote":"350 kWh per year"}}"""
        val w = world(
            FakeAnswer(F2_LABEL, match = "\"kwh_per_year\":{\"value\"", side = "ON_DEVICE", text = answer("350")),
            FakeAnswer(F2_LABEL, side = "ON_DEVICE", text = answer("\"350\"")),
        )
        val facts = w.core.readLabel("Fridge 350 kWh per year 120 V").answer?.get("facts") as? JsonObject
        assertEquals(listOf("350", "120"), listOf("kwh_per_year", "volts").map { (facts?.get(it) as? JsonObject)?.get("value")?.jsonPrimitive?.content })
    }

    @Test fun aThingThatRunsAllDayIsReadAsTwentyFourHours() = runTest {
        val w = world(FakeAnswer(F3_HOURS, side = "ON_DEVICE", text = """{"items":[{"thing_name":"Fridge","hours_per_day":1}]}"""))
        val matched = w.core.readHours("fridge runs all day", listOf("Fridge")).answer?.get("matched") as? JsonArray
        assertEquals(listOf("24"), matched.orEmpty().map { it.jsonObject.getValue("hours_per_day").jsonPrimitive.content })
    }

    /** On the Pixel (25 Nov 2026) "fridge runs all night" came back as 24 hours: a number the line does not hold. */
    @Test fun allNightNeverTakesThePhonesNumber() = runTest {
        val w = world(FakeAnswer(F3_HOURS, side = "ON_DEVICE", text = """{"items":[{"thing_name":"Fridge","hours_per_day":24}]}"""))
        val answer = assertNotNull(w.core.readHours("fridge runs all night", listOf("Fridge")).answer)
        assertEquals(0, (answer["matched"] as JsonArray).size + (answer["pick"] as JsonArray).size)
        assertEquals(listOf("Fridge"), (answer["unread"] as JsonArray).map { it.jsonPrimitive.content })
    }

    /** On the web (25 Nov 2026) the model quoted "A/C rated input" for 1350: asked once more, as on web. */
    private val quotedWithout = """{"watts":{"value":1350,"quote":"A/C rated input"},"volts":null,"amps":null,"kwh_per_year":null}"""

    private fun watts(answer: JsonObject?) =
        ((answer?.get("facts") as? JsonObject)?.get("watts") as? JsonObject)?.get("value")?.jsonPrimitive?.content

    @Test fun aQuoteWithoutItsNumberIsAskedForOnceMore() = runTest {
        val good = """{"watts":{"value":1350,"quote":"A/C rated input 1,350 W"},"volts":null,"amps":null,"kwh_per_year":null}"""
        val w = world(FakeAnswer(F2_LABEL, match = "broke this rule", side = "ON_DEVICE", text = good),
            FakeAnswer(F2_LABEL, side = "ON_DEVICE", text = quotedWithout))
        assertEquals("1350", watts(w.core.readLabel("A/C rated input 1,350 W").answer))
        assertEquals(2, w.engine.calls.count { it.spec.feature == F2_LABEL })
    }

    @Test fun twiceWithoutTheNumberStaysRefused() = runTest {
        val w = world(FakeAnswer(F2_LABEL, side = "ON_DEVICE", text = quotedWithout))
        val answer = w.core.readLabel("A/C rated input 1,350 W").answer
        assertNull(watts(answer))
        assertEquals(listOf("watts"), (answer?.get("refused") as? JsonArray).orEmpty().map { it.jsonPrimitive.content })
        assertEquals(2, w.engine.calls.count { it.spec.feature == F2_LABEL })
    }

    /** A field an example leaves empty, or shows as a bare value, teaches the phone's model a wrong shape for it. */
    @Test fun everyPhoneExampleShowsEveryFieldItsShapeHolds() = runTest {
        val faults = mutableListOf<String>()
        for (case in cases) {
            val w = echoing(case)
            case.read(w)
            val prompt = w.engine.calls.first { it.spec.feature == case.feature }.prompt
            val example = Json.parseToJsonElement(assertNotNull(exampleAnswer(prompt), case.feature)).jsonObject
            val shape = Json.parseToJsonElement(Shared.text("schemas/" + schemaPath(case.feature))).jsonObject
            for ((field, rule) in shape.getValue("properties").jsonObject) {
                val shown = example[field]
                val holdsObject = (rule.jsonObject["anyOf"] as? JsonArray).orEmpty()
                    .any { (it.jsonObject["type"] as? JsonPrimitive)?.content == "object" }
                when {
                    shown == null || shown is JsonNull -> faults += "${case.feature}.$field: empty"
                    holdsObject && shown !is JsonObject -> faults += "${case.feature}.$field: a bare value"
                    shown is JsonArray && shown.isEmpty() -> faults += "${case.feature}.$field: no item"
                }
            }
        }
        assertEquals(emptyList(), faults)
    }
}

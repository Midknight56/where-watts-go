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
 * Phone models wrap their JSON in a code fence, sometimes with words around it, and answer a bare list where the shape
 * wants an object with one list. Each read takes these shapes; the shape check and the app's checks still run.
 */
@RunWith(RobolectricTestRunner::class)
class ModelShapesTest {
    @BeforeTest fun install() = TestShared.install()

    private suspend fun TestScope.world(feature: String, text: String): DebugWorld {
        val w = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, side = "ON_DEVICE", text = text)))
        w.core.start()
        w.setOnline(false)
        return w
    }

    private fun fenced(json: String) = "```json\n$json\n```"
    private fun wrapped(json: String) = "Here is the answer:\n${fenced(json)}\nI hope this helps."
    private fun picture() = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
    private val label = """{"watts":{"value":7.5,"quote":"Lamp rated 7.5 W"},"volts":null,"amps":null,"kwh_per_year":null}"""
    private fun watts(answer: JsonObject?) =
        ((answer?.get("facts") as? JsonObject)?.get("watts") as? JsonObject)?.get("value")?.jsonPrimitive?.content

    @Test fun aFencedLabel() = runTest {
        assertEquals("7.5", watts(world(F2_LABEL, fenced(label)).core.readLabel("Lamp rated 7.5 W").answer))
    }

    @Test fun aLabelWithWordsAroundTheFence() = runTest {
        assertEquals("7.5", watts(world(F2_LABEL, wrapped(label)).core.readLabel("Lamp rated 7.5 W").answer))
    }

    @Test fun labelPhotoWordsInAFence() = runTest {
        val out = world(F1_LABEL_TEXT, fenced("""{"text":"Model X 150 W"}""")).core.readLabelPhoto(picture(), ByteArray(8))
        assertEquals("Model X 150 W", out.answer?.get("text")?.jsonPrimitive?.content)
    }

    @Test fun hoursAsABareList() = runTest {
        val answer = world(F3_HOURS, """[{"thing_name":"Fridge","hours_per_day":10}]""").core.readHours("fridge 10 hours", listOf("Fridge")).answer
        assertEquals(listOf("Fridge"), (answer?.get("matched") as? JsonArray).orEmpty().map { it.jsonObject.getValue("thing_name").jsonPrimitive.content })
    }

    @Test fun differentHoursForTheSameThingAskThePerson() = runTest {
        val text = """{"items":[{"thing_name":"TV","hours_per_day":3},{"thing_name":"TV","hours_per_day":8}]}"""
        val answer = assertNotNull(world(F3_HOURS, text).core.readHours(
            "tv 3 hours on weekdays and 8 on weekends", listOf("Fridge", "TV", "A/C", "Fan", "Light"),
        ).answer)
        assertEquals(emptyList(), answer.getValue("matched").jsonArray.toList())
        assertEquals(emptyList(), answer.getValue("pick").jsonArray.toList())
        assertEquals(listOf(JsonPrimitive("TV")), answer.getValue("unread").jsonArray.toList())
    }

    @Test fun equalHoursForTheSameThingCountOnce() = runTest {
        val text = """{"items":[{"thing_name":"TV","hours_per_day":3},{"thing_name":"TV","hours_per_day":3}]}"""
        val answer = assertNotNull(world(F3_HOURS, text).core.readHours("tv 3 hours", listOf("TV")).answer)
        assertEquals(1, answer.getValue("matched").jsonArray.size)
    }

    @Test fun aFencedBill() = runTest {
        fun fact(value: String, quote: String) = """{"value":$value,"quote":"$quote"}"""
        val bill = """{"period_start":${fact("\"2026-10-01\"", "From 2026-10-01")},"period_end":${fact("\"2026-10-31\"", "To 2026-10-31")},""" +
            """"kwh_billed":${fact("400", "Energy used 400 kWh")},"total_amount":${fact("150", "Total 150.00")},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"""
        val out = world(F4_BILL, wrapped(bill)).core.readBill("From 2026-10-01 To 2026-10-31 Energy used 400 kWh Total 150.00")
        assertEquals("true", out.answer?.get("ok")?.jsonPrimitive?.content)
    }

    @Test fun aFencedMeterReading() = runTest {
        val out = world(F5_METER, fenced("""{"digits":"1000","unit":"kWh","meter_number":""}""")).core.readMeter(picture(), ByteArray(8), "2026-10-31")
        assertEquals("true", out.answer?.get("ok")?.jsonPrimitive?.content)
    }

    @Test fun recordedWrongMeterAnswersStayOffScreen() = runTest {
        val cases = mapOf(
            "kWh above 01234.7" to "012347",
            "TOTAL kWh 88213 and PEAK kWh 01120" to "8821301120",
            "GAS METER, 03321 m3" to "03321",
            "MODEL FOCUS AX, SERIAL 12345678" to "12345678",
            "SN 884213, kWh, 00912, 240V" to "8842130091224060200",
        )
        for ((pictureLabel, digits) in cases) {
            val out = world(F5_METER, """{"digits":"$digits"}""").core.readMeter(picture(), ByteArray(8), "2026-10-31")
            assertFalse(out.answer?.get("ok")?.jsonPrimitive?.booleanOrNull == true, pictureLabel)
        }
    }

    @Test fun meterNeedsThePrintedUnitAndAllowsLeadingZeroes() = runTest {
        val cases = listOf(Triple("01234", "kWh", 1234), Triple("45598", "kWh", 45598), Triple("07210", "KILOWATTHOURS", 7210))
        for ((digits, unit, expected) in cases) {
            val out = world(F5_METER, """{"digits":"$digits","unit":"$unit","meter_number":""}""").core.readMeter(picture(), ByteArray(8), "2026-10-31")
            assertEquals(expected, out.answer?.get("reading")?.jsonObject?.get("value")?.jsonPrimitive?.intOrNull)
        }
        val gas = world(F5_METER, """{"digits":"03321","unit":"m3"}""").core.readMeter(picture(), ByteArray(8), "2026-10-31")
        assertFalse(gas.answer?.get("ok")?.jsonPrimitive?.booleanOrNull == true)
    }

    @Test fun cutLinesAsABareList() = runTest {
        val line = "Start with the Fridge."
        val w = world(F7_CUTS, fenced("""[{"thing_name":"Fridge","text":"$line"}]"""))
        Seed.workspace(w.core)
        assertTrue(w.core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        assertTrue(w.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000)))
        assertEquals(CutTip("Fridge", line, "device"), w.core.writeCuts())
        val event = w.core.telemetry.events.value.single { it.name == "cut_write" }
        assertEquals(mapOf("count" to 1, "source" to "device"), event.params)
    }

    private fun DebugWorld.seedCuts(names: List<String>) {
        Seed.workspace(core)
        names.forEachIndexed { index, name ->
            assertTrue(core.saveThing(ThingUse(name, 150.0 - index, null, null, null, 8.0, 100.0),
                "thing-$index", "typed", "none", emptyMap(), null))
        }
        assertTrue(core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000)))
    }

    @Test fun recordedCutListKeepsTheFirstNamedThing() = runTest {
        val names = listOf("A/C", "Fridge", "Fan", "TV", "Light", "Kettle", "Iron", "Dryer")
        val cuts = names.joinToString(",") { """{"thing_name":"$it","text":"Start with the $it."}""" }
        val w = world(F7_CUTS, """{"cuts":[$cuts]}""")
        w.seedCuts(names)
        assertEquals(CutTip("A/C", "Start with the A/C.", "device"), w.core.writeCuts())
    }

    @Test fun aNumberInTheExactThingNameCanBeShown() = runTest {
        val name = "PlayStation 5"
        val text = "Start with the PlayStation 5."
        val w = world(F7_CUTS, """{"cuts":[{"thing_name":"$name","text":"$text"}]}""")
        w.seedCuts(listOf(name))
        assertEquals(CutTip(name, text, "device"), w.core.writeCuts())
    }

    @Test fun shortenedNamesAndAddedNumbersAreStillRefused() = runTest {
        val cases = mapOf(
            "AC 12000 BTU" to "Start with the AC.",
            "My brother's upstairs window air conditioner 12000 BTU" to "Start with the My.",
            "PlayStation 5" to "Start with the PlayStation 5. Save 10.",
        )
        for ((name, text) in cases) {
            val w = world(F7_CUTS, """{"cuts":[{"thing_name":"$name","text":"$text"}]}""")
            w.seedCuts(listOf(name))
            assertNull(w.core.writeCuts(), name)
        }
    }

    @Test fun aNoteInAFence() = runTest {
        val body = "Could you please check the estimated reading on my bill?"
        val note = world(F8_NOTE, wrapped("""{"subject":"Please check my bill","body":"$body"}""")).core.writeNote("estimated")
        assertEquals(builtinNote("estimated", body).copy(side = "device"), note)
    }

    @Test fun aBadValueInAFenceIsStillRefused() = runTest {
        val bad = """{"watts":{"value":"seven","quote":"Lamp rated 7.5 W"},"volts":null,"amps":null,"kwh_per_year":null}"""
        assertNull(watts(world(F2_LABEL, wrapped(bad)).core.readLabel("Lamp rated 7.5 W").answer))
    }
}

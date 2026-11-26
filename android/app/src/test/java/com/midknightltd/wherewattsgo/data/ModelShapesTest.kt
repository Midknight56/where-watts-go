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

    @Test fun aFencedBill() = runTest {
        fun fact(value: String, quote: String) = """{"value":$value,"quote":"$quote"}"""
        val bill = """{"period_start":${fact("\"2026-10-01\"", "From 2026-10-01")},"period_end":${fact("\"2026-10-31\"", "To 2026-10-31")},""" +
            """"kwh_billed":${fact("400", "Energy used 400 kWh")},"total_amount":${fact("150", "Total 150.00")},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"""
        val out = world(F4_BILL, wrapped(bill)).core.readBill("From 2026-10-01 To 2026-10-31 Energy used 400 kWh Total 150.00")
        assertEquals("true", out.answer?.get("ok")?.jsonPrimitive?.content)
    }

    @Test fun aFencedMeterReading() = runTest {
        val out = world(F5_METER, fenced("""{"digits":"1000"}""")).core.readMeter(picture(), ByteArray(8), "2026-10-31")
        assertEquals("true", out.answer?.get("ok")?.jsonPrimitive?.content)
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

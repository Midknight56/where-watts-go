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
 * A phone model answers in Markdown ("1. **Circle**"). Every place that shows model words shows plain text: the marks
 * go and the words stay. The person's own words, and quotes checked against them, are never changed.
 */
@RunWith(RobolectricTestRunner::class)
class ModelWordsTest {
    @BeforeTest fun install() = TestShared.install()

    private suspend fun TestScope.world(feature: String, text: String): DebugWorld {
        val w = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, side = "ON_DEVICE", text = text)))
        w.core.start()
        w.setOnline(false)
        return w
    }

    private fun picture() = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
    private fun words(answer: JsonObject?, key: String) = answer?.get(key)?.jsonPrimitive?.content

    @Test fun labelPhotoWords() = runTest {
        val w = world(F1_LABEL_TEXT, """{"text":"**Model X** 150 W"}""")
        assertEquals("Model X 150 W", words(w.core.readLabelPhoto(picture(), ByteArray(8)).answer, "text"))
    }

    @Test fun hoursAMarkedNameStillMatchesItsThing() = runTest {
        val w = world(F3_HOURS, """{"items":[{"thing_name":"**Fridge**","hours_per_day":10}]}""")
        val answer = w.core.readHours("fridge 10 hours", listOf("Fridge")).answer!!
        assertEquals(listOf("Fridge"), answer.getValue("matched").jsonArray.map { it.jsonObject.getValue("thing_name").jsonPrimitive.content })
    }

    @Test fun aPhotoBillShowsItsQuotesWithoutMarks() = runTest {
        fun fact(value: String, quote: String) = """{"value":$value,"quote":"**$quote**"}"""
        val w = world(F4_BILL, """{"period_start":${fact("\"2026-10-01\"", "From 2026-10-01")},"period_end":${fact("\"2026-10-31\"", "To 2026-10-31")},""" +
            """"kwh_billed":${fact("400", "Energy used 400 kWh")},"total_amount":${fact("150", "Total 150.00")},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}""")
        val answer = w.core.readBill("", picture(), 64).answer!!
        assertEquals("Energy used 400 kWh", answer.getValue("bill").jsonObject.getValue("quotes").jsonObject.getValue("kwh_billed").jsonPrimitive.content)
    }

    @Test fun cutListLines() = runTest {
        val line = "Please run it {{HOURS}} hours a day instead of {{HOURS_NOW}} to save {{SAVE_KWH}} and {{SAVE_MONEY}}."
        val w = world(F7_CUTS, """{"cuts":[{"thing_name":"**Fridge**","text":"**$line**"}]}""")
        Seed.workspace(w.core)
        assertTrue(w.core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        assertTrue(w.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000)))
        val cut = w.core.writeCuts().single()
        assertTrue(cut.text.startsWith("Please run it ") && "*" !in cut.text, "the model's line, plain: ${cut.text}")
    }

    @Test fun providerNote() = runTest {
        val w = world(F8_NOTE, """{"subject":"## Please check my bill","body":"**Hello**, please check it."}""")
        val note = w.core.writeNote("estimated")
        assertEquals("Please check my bill" to "Hello, please check it.", note.subject to note.body)
    }

    @Test fun tryIt() = runTest {
        val w = world(MODEL_TEST, "1. **Circle**\n2. *Square*")
        assertEquals("1. Circle\n2. Square", (w.core.tryDevice("two shapes") as TryOut.Answer).text)
    }
}

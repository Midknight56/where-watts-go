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

    @Test fun refusesMarkedCutWording() = runTest {
        val line = "Start with the Fridge."
        val w = world(F7_CUTS, """{"cuts":[{"thing_name":"**Fridge**","text":"**$line**"}]}""")
        Seed.workspace(w.core)
        assertTrue(w.core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        assertTrue(w.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000)))
        assertNull(w.core.writeCuts())
    }

    @Test fun refusesMarkedProviderWording() = runTest {
        val w = world(F8_NOTE, """{"subject":"Bill check","body":"Could you please **check** the estimated reading?"}""")
        assertEquals(builtinNote("estimated"), w.core.writeNote("estimated"))
    }


    @Test fun recordedCutRepliesUseOnlyAppWords() = runTest {
        val texts = listOf(
            "Cut {{SAVE_MONEY}} for A/C, save {{SAVE_KWH}} KWH, estimate {{HOURS}} hours, now {{HOURS_NOW}} hours.",
            "A/C - {{SAVE_MONEY}} - {{SAVE_KWH}} - {{HOURS}} hours - {{HOURS_NOW}} hours",
            "Cut {{SAVE_MONEY}} for A/C, {{SAVE_KWH}} kWh, {{HOURS}} hours, {{HOURS_NOW}} hours.",
            "Cut {{SAVE_MONEY}} for energy savings, using {{SAVE_KWH}} KWH and {{HOURS}} hours, now at {{HOURS_NOW}}",
            "Cut the A/C to {{SAVE_MONEY}} and {{SAVE_KWH}}, saving {{HOURS}} of energy, now {{HOURS_NOW}}",
            "Cut {{SAVE_MONEY}} for {{SAVE_KWH}} and {{HOURS}} hours, adjusting from {{HOURS_NOW}}",
            "Cut A/C to save {{SAVE_MONEY}} and {{SAVE_KWH}} over {{HOURS}} hours, compared to {{HOURS_NOW}}.",
            "Cut {{HOURS}} hours to {{SAVE_KWH}}, saving {{SAVE_MONEY}}.",
            "Light bulb changes save {{SAVE_MONEY}} & {{SAVE_KWH}}, implementing {{HOURS}} hours of brightness changes, now {{HOURS_NOW}}",
            "Start with the A/C and turn off the Fridge.",
            "Start with the Fridge.",
        )
        val answers = texts.mapIndexed { index, text ->
            val name = if (index == 8) "Light bulb" else "A/C"
            FakeAnswer(F7_CUTS, side = "ON_DEVICE", times = 1, text = buildJsonObject {
                put("cuts", JsonArray(listOf(buildJsonObject {
                    put("thing_name", name)
                    put("text", text)
                })))
            }.toString())
        }
        val w = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true), answers = answers)
        w.core.start()
        w.setOnline(false)
        Seed.workspace(w.core)
        for ((name, watts) in listOf("A/C" to 1500.0, "Fridge" to 150.0, "Light bulb" to 60.0)) {
            assertTrue(w.core.saveThing(ThingUse(name, watts, null, null, null, 8.0, 100.0)))
        }
        assertTrue(w.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000)))
        val cards = cutCards(w.core.workspace.value)
        assertEquals(listOf("A/C", "Fridge", "Light bulb"), cards.map { it.name })
        texts.forEach { assertNull(w.core.writeCuts(), it) }
        assertEquals(texts.size, w.engine.calls.count { it.spec.feature == F7_CUTS })
        assertTrue(cards.all { it.text.startsWith("Run it ") })
        assertEquals(cards, cutCards(w.core.workspace.value))
        val events = w.core.telemetry.events.value.filter { it.name == "cut_write" }
        assertEquals(List(texts.size) { mapOf("count" to cards.size, "source" to "builtin") }, events.map { it.params })
    }

    @Test fun recordedProviderRepliesUseTheAppNote() = runTest {
        val bodies = listOf(
            "Dear [Power Provider Name],\n\nI am writing to politely request a review of my recent bill, dated {{BILL_DATE}}.  The bill appears to be based on an estimated reading.\n\nPlease check the account {{ACCOUNT}} and verify the accuracy of the billing.\n\nThank you for your time and assistance.\n\nSincerely,\n{{NAME}}\n\n readings: {{READINGS_TABLE}}",
            "Dear {{POWER_PROVIDER}},",
            "the readings taken on {{READINGS_TABLE}} are attached",
            "Could you please check the estimated reading for Example Power?",
            "Could you please check the estimated reading with Bill?",
            "Could you please check the estimated reading on bill two?",
            "Could you please check the estimated reading? Could you please check the bill?",
            "Could you please check the bill?",
        )
        for (body in bodies) {
            val w = world(F8_NOTE, buildJsonObject {
                put("subject", "Please check")
                put("body", body)
            }.toString())
            assertEquals(builtinNote("estimated"), w.core.writeNote("estimated"), body)
        }
    }

    @Test fun providerNoteUsesTheAppFactsAndSubject() = runTest {
        val request = "Could you please check why my meter readings do not match the bill?"
        val values = mapOf("NAME" to "Alex", "ACCOUNT" to "A-74", "BILL_DATE" to "Oct 31, 2026", "READINGS_TABLE" to "Oct 31 1000")
        val expected = "Hello,\n\n$request\n\nMy account is A-74. My bill is dated Oct 31, 2026. Here are my meter readings:\n\nOct 31 1000\n\nThank you,\nAlex"
        for (subject in listOf("Refund 123", "Bill check")) {
            val w = world(F8_NOTE, """{"subject":"$subject","body":"$request"}""")
            val note = w.core.writeNote("readings_differ")
            val filled = fillNote(note.subject, note.body, values)
            assertEquals("device", note.side)
            assertEquals("Please check my power bill", filled.word("subject"))
            assertEquals(expected, filled.word("body"))
        }
    }

    @Test fun tryIt() = runTest {
        val w = world(MODEL_TEST, "1. **Circle**\n2. *Square*")
        assertEquals("1. Circle\n2. Square", (w.core.tryDevice("two shapes") as TryOut.Answer).text)
    }
}

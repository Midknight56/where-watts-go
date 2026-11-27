package com.midknightltd.wherewattsgo.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import com.midknightltd.wherewattsgo.logic.word
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(ParameterizedRobolectricTestRunner::class)
class PhoneBankTest(private val name: String, private val read: String, private val rowText: String) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun cases(): List<Array<Any>> {
            val files = TestShared.dir.resolve("fixtures/phone-bank").listFiles()
                ?.filter { it.extension == "json" }.orEmpty()
            check(files.isNotEmpty()) { "The phone bank is missing" }
            return files.sortedBy { it.name }.flatMap { file ->
                Json.parseToJsonElement(file.readText(Charsets.UTF_8)).jsonArray.mapIndexed { index, value ->
                    val row = value.jsonObject
                    arrayOf<Any>("${row.word("id")} replay ${index + 1}", file.nameWithoutExtension, row.toString())
                }
            }
        }
    }

    @Test fun replaysPhoneAnswer() = runTest {
        TestShared.install()
        val row = Json.parseToJsonElement(rowText).jsonObject
        val feature = when (read) {
            "label" -> F2_LABEL
            "hours" -> F3_HOURS
            "bill", "billphoto" -> F4_BILL
            "labelphoto" -> F1_LABEL_TEXT
            "meter" -> F5_METER
            "cuts" -> F7_CUTS
            "note" -> F8_NOTE
            else -> error("Unknown phone read $read")
        }
        val raw = row.getValue("raw").jsonArray
        val replies = raw.map { FakeAnswer(feature, text = it.jsonPrimitive.content, times = 1) }
        // The recorded policy refusal became OTHER in the phone app.
        val refused = row.word("model_error")?.let { FakeAnswer(feature, error = "other", times = 1) }
        val script = replies + listOfNotNull(refused)
        val world = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false), online = false,
            answers = script)
        world.core.start()

        val actual = replay(world.core, row.getValue("input").jsonObject)

        val expected = row["expect_android"] ?: row.getValue("expect")
        assertEquals(expected.numericValues(), actual.numericValues(), name)
        assertEquals(script.size, world.engine.calls.size, name)
        assertTrue(world.engine.calls.all { it.spec.mode == Mode.ONLY_ON_DEVICE }, name)
    }

    private suspend fun replay(core: Core, input: JsonObject): JsonElement {
        val text = input.word("text").orEmpty()
        val names = (input["names"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content }
        return when (read) {
            "label" -> core.readLabel(text).answer?.let {
                JsonObject(it + ("flag" to JsonPrimitive(it.word("flag") != null)))
            } ?: JsonNull
            "hours" -> core.readHours(input.word("line")!!, names).answer ?: JsonNull
            "bill" -> core.readBill(text).answer ?: JsonNull
            "billphoto" -> core.readBill("", picture(), 1).answer ?: JsonNull
            "labelphoto" -> core.readLabelPhoto(picture(), ByteArray(1)).answer?.get("text") ?: JsonNull
            "meter" -> core.readMeter(picture(), ByteArray(1), input.word("at")!!).answer ?: JsonNull
            "cuts" -> {
                Seed.workspace(core)
                names.forEachIndexed { index, name ->
                    assertTrue(core.saveThing(ThingUse(name, watts = 150.0 - index, hours = 8.0), "thing-$index"))
                }
                assertTrue(core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000)))
                core.writeCuts()?.let { tip ->
                    buildJsonObject {
                        put("thing_name", tip.name)
                        put("text", tip.text)
                    }
                } ?: JsonNull
            }
            "note" -> {
                val note = core.writeNote(input.word("kind")!!)
                buildJsonObject {
                    put("subject", note.subject)
                    put("body", note.body)
                }
            }
            else -> error("Unknown phone read $read")
        }
    }

    private fun picture() = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)

    // Compare numbers by value, including when the phone writes an integer as 8.0.
    private fun JsonElement.numericValues(): JsonElement = when (this) {
        is JsonObject -> JsonObject(mapValues { (_, value) -> value.numericValues() })
        is JsonArray -> JsonArray(map { it.numericValues() })
        is JsonPrimitive -> if (isString) this else content.toBigDecimalOrNull()
            ?.stripTrailingZeros()?.let { JsonPrimitive(it) } ?: this
    }
}

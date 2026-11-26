package com.midknightltd.wherewattsgo.logic

import com.midknightltd.hybridkit.guard.DirSchemaSource
import com.midknightltd.hybridkit.guard.SchemaGuard
import java.io.File
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

@RunWith(Parameterized::class)
class MeterPhoneRecountTest(private val id: String, private val raw: String, private val expected: JsonElement) {
    @BeforeTest fun install() = TestShared.install()

    @Test fun checksPhoneAnswer() {
        val schema = "ai/f5_meter_device.schema.json"
        val guard = SchemaGuard(DirSchemaSource(File(TestShared.dir, "schemas")))
        val answer = (guard.shape(schema, raw) as? JsonObject)?.takeIf { guard.check(schema, it).ok }
        val checked = answer?.let {
            checkMeter(it.getValue("digits").jsonPrimitive.content, "2026-10-31", null,
                unit = it.word("unit"), device = true, meterNumber = it.word("meter_number"))
        }
        val actual = checked?.get("reading")?.jsonObject?.get("value") ?: checked?.get("reason")
        assertEquals(expected, actual ?: JsonNull, id)
    }

    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun cases(): List<Array<Any>> {
            val fixture = TestShared.fixture("meter-phone-recount.json")
            return (TestShared.cases(fixture, "cases") + TestShared.cases(fixture, "edges")).map {
                arrayOf(it.getValue("id").jsonPrimitive.content, it.getValue("raw").jsonPrimitive.content, it.getValue("expected"))
            }
        }
    }
}

package com.midknightltd.wherewattsgo.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlin.test.*
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class MeterSerialSweepTest {
    @BeforeTest fun install() = TestShared.install()

    private suspend fun TestScope.read(field: String): JsonObject? {
        val raw = TestShared.fixture("meter-serial-sweep.json").getValue(field).jsonPrimitive.content
        val world = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(F5_METER, side = "ON_DEVICE", text = raw)))
        world.core.start()
        world.setOnline(false)
        val image = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
        return world.core.readMeter(image, ByteArray(8), "2026-10-31").answer
    }

    @Test fun acceptsAReadingWithAValidUnitWithoutAMeterNumberField() = runTest {
        assertEquals(false, read("before")?.get("ok")?.jsonPrimitive?.boolean)
        assertEquals(884213, read("after")?.get("reading")?.jsonObject?.get("value")?.jsonPrimitive?.int)
    }

    @Test fun refusesDigitsThatRepeatTheMeterNumber() = runTest {
        assertEquals("digits", read("withDuplicateSerial")?.get("reason")?.jsonPrimitive?.content)
    }

    @Test fun usesTheReadingWhenTheMeterNumberDiffers() = runTest {
        assertEquals(912, read("withSeparateSerial")?.get("reading")?.jsonObject?.get("value")?.jsonPrimitive?.int)
    }
}

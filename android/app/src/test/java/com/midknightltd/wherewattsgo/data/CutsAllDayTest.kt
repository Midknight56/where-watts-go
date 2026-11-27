package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import com.midknightltd.wherewattsgo.logic.obj
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.test.runTest
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

/** A thing that already runs all day (a fridge at 24 hours) gets no "one hour less" cut, as on web. */
@RunWith(RobolectricTestRunner::class)
class CutsAllDayTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun aFridgeAt24HoursIsNotACut() = runTest {
        val world = DebugWorld(backgroundScope, online = false)
        val core = world.core
        Seed.workspace(core)
        val sample = TestShared.fixture("logic/savings.json")
        val ac = ThingUse.from(sample.obj("thing"))
        assertTrue(core.saveThing(ac.copy(name = "Fridge", watts = 150.0, hours = 24.0)))
        assertTrue(core.saveThing(ac.copy(name = "Fan", watts = 60.0)))
        assertTrue(core.saveBill(BillRecord.from(sample.obj("bill"))))
        val names = cutCards(core.workspace.value).map { it.name }
        assertFalse("Fridge" in names, names.toString())
        assertTrue("Fan" in names, names.toString())
    }
}

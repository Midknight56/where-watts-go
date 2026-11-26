package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import com.midknightltd.wherewattsgo.logic.formatBillShare
import com.midknightltd.wherewattsgo.logic.obj
import com.midknightltd.wherewattsgo.logic.splitLine
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.test.runTest
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class JourneyTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun happyPathAndOfflineFallback() = runTest {
        val world = DebugWorld(backgroundScope, online = false)
        val core = world.core
        Seed.workspace(core)
        val sample = TestShared.fixture("logic/savings.json")
        val ac = ThingUse.from(sample.obj("thing"))
        assertNull(core.readLabel("Unreadable").answer)
        for (thing in listOf(ac, ac.copy(name = "Fan", watts = 60.0),
            ac.copy(name = "TV", watts = 80.0), ac.copy(name = "Pump", watts = 200.0),
            ac.copy(name = "Lamp", watts = 15.0))) assertTrue(core.saveThing(thing))
        assertTrue(core.saveBill(BillRecord.from(sample.obj("bill"))))
        assertEquals(5, core.wattsSplit().slices.size)
        assertEquals("$61 of your $150", formatBillShare(core.wattsSplit().slices.first().cost!!, "USD"))
        assertEquals("Your list explains 204.6 of 400 kWh.", splitLine(core.wattsSplit()))
        assertNull(core.writeCuts())
        val cuts = cutCards(core.workspace.value)
        assertEquals(5, cuts.size)
        assertTrue(cuts.any { it.text.contains("20.25 kWh") && it.text.contains("$8") })
        repeat(2) { assertTrue(core.saveThing(ac)) }
        assertEquals("over", core.wattsSplit().state)
        assertNull(core.wattsSplit().unexplained)
    }
}

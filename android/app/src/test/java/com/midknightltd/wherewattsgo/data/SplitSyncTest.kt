package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.*
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonNull
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class SplitSyncTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun secondCoreRebuildsTheSameSplit() = runTest {
        val world = DebugWorld(backgroundScope, signedIn = true)
        val first = world.core
        Seed.workspace(first)
        val sample = TestShared.fixture("logic/savings.json")
        assertTrue(first.saveThing(ThingUse.from(sample.obj("thing"))))
        val bill = BillRecord.from(sample.obj("bill"))
        assertTrue(first.saveBill(bill))
        first.savePrivate { it.copy(consent = first.consent.copy(syncOn = true)) }
        first.syncNow()
        val path = "users/uid-test/workspaces/${first.workspace.value.record!!.id}/bills/${bill.id}"
        assertEquals(JsonNull, world.account.read(path)?.get("split"))
        val second = Core(DebugWorld(backgroundScope).env.copyForWattsTest(world.account))
        assertTrue(second.pullWattsWorkspace(first.workspace.value.record!!.id))
        assertEquals(first.wattsSplit(), second.wattsSplit())
        assertEquals("$61 of your $150", formatBillShare(second.wattsSplit().slices.single().cost!!, "USD"))
    }
}

internal fun Env.copyForWattsTest(account: Account) = Env(
    store, account, engine, deviceControl, prefs, signal, configValue, refreshConfig, ledgerStore,
    jobStore, clock, deviceId, scope, today,
)

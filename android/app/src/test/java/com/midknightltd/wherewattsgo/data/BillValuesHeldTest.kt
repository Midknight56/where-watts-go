package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.Shared
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertIs
import kotlin.test.assertTrue

/** The customer name, account number and service address of a saved bill are held on every cloud send, not only the watts read. */
class BillValuesHeldTest {
    private val bill = BillRecord(
        id = "bill-test", start = "2026-10-01", end = "2026-10-31", kwh = 512.0, cents = 9120,
        accountNumber = " 40021187 ", customerName = "Ada Renter", serviceAddress = "12 Copper Lane",
    )

    @After fun resetTables() {
        TestShared.install()
        Shared.clear()
    }

    private suspend fun TestScope.start(saved: Workspace = Workspace()): DebugWorld {
        resetTables()
        val world = DebugWorld(
            backgroundScope,
            deviceStore = MemoryStore(workspace = saved),
            answers = List(4) { FakeAnswer(MODEL_TEST, text = "A reply.") },
        )
        world.core.start()
        Seed.workspace(world.core)
        world.core.answerEligibility(true, "US")
        world.core.setCloudHelp(true)
        world.core.whatGoesUp.presenter = { Decision.SEND }
        return world
    }

    private suspend fun DebugWorld.expectHeld(prompt: String, sent: Int) {
        val leak = assertFailsWith<PersonalDataLeak> { core.whatGoesUp.ask(Payload(MODEL_TEST, prompt)) }
        assertEquals(listOf("value"), leak.findings)
        assertEquals(null, core.tryCloud(prompt))
        assertEquals(sent, engine.calls.size)
    }

    @Test fun holdsAnAccountNumberFromABillSavedBeforeStartup() = runTest {
        start(Workspace(bills = mapOf(bill.id to bill))).expectHeld("Why is account 40021187 so high?", 0)
    }

    @Test fun holdsTheNameAndAddressOfABillSavedAfterStartup() = runTest {
        val world = start()
        assertIs<TryOut.Answer>(world.core.tryCloud("Why is Ada Renter at 12 Copper Lane so high?"))
        assertEquals(1, world.engine.calls.size)

        assertTrue(world.core.replaceWorkspace(world.core.workspace.value.copy(bills = mapOf(bill.id to bill))))

        world.expectHeld("Why is Ada Renter so high?", 1)
        world.expectHeld("Power use at 12 Copper Lane", 1)
        world.expectHeld("Account 40021187 this month", 1)
    }

    @Test fun aDeletedBillNoLongerHoldsItsValues() = runTest {
        val world = start(Workspace(bills = mapOf(bill.id to bill)))
        world.expectHeld("Account 40021187 this month", 0)

        assertTrue(world.core.replaceWorkspace(world.core.workspace.value.copy(bills = emptyMap())))

        assertIs<TryOut.Answer>(world.core.tryCloud("Account 40021187 this month"))
        assertEquals(1, world.engine.calls.size)
    }
}

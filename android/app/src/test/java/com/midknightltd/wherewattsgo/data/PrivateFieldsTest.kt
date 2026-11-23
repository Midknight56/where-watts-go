package com.midknightltd.wherewattsgo.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.*
import com.midknightltd.wherewattsgo.ui.Seed
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class PrivateFieldsTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun privateBillFieldsStayLocalAndBillReadCannotUseCloud() = runTest {
        val w = DebugWorld(backgroundScope, answers = listOf(FakeAnswer(F8_NOTE, text = """{"subject":"Hi","body":"Hello"}""")))
        val core = w.core
        core.start()
        assertEquals(Mode.ONLY_ON_DEVICE, core.router.feature(F4_BILL).mode)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        assertTrue(core.cloudOpen())
        Seed.workspace(core)
        val sample = TestShared.fixture("logic/savings.json")
        val bill = BillRecord.from(sample.obj("bill")).copy(
            accountNumber = "TEST ACCOUNT", customerName = "TEST CUSTOMER", serviceAddress = "TEST ADDRESS",
            billText = "TEST BILL TEXT", photoLocalId = "TEST PHOTO",
            quotes = mapOf("total_amount" to "Total 150 TEST ACCOUNT TEST CUSTOMER TEST ADDRESS"),
        )
        assertTrue(core.saveBill(bill))
        val payload = assertIs<Core.CloudRecord.Ok>(core.cloudRecord("uid", "bills/${bill.id}")).data.toString()
        val forbidden = listOf("account_number", "customer_name", "service_address", "bill_text", "photo_local_id",
            "TEST ACCOUNT", "TEST CUSTOMER", "TEST ADDRESS", "TEST BILL TEXT", "TEST PHOTO")
        for (value in forbidden) assertFalse(payload.contains(value), payload)
        assertNull(core.readBill(bill.billText!!).answer)
        assertTrue(w.engine.calls.none { it.spec.mode != Mode.ONLY_ON_DEVICE })
        val note = async { core.writeNote("estimated") }
        runCurrent()
        assertNotNull(core.sheetFlow.value).answer.complete(Decision.SEND)
        note.await()
        val cloud = w.engine.calls.single { it.spec.mode == Mode.ONLY_IN_CLOUD }
        for (value in forbidden) assertFalse(cloud.prompt.contains(value), cloud.prompt)
    }

    @Test fun photoRequiresAFreshYes() = runTest {
        val w = DebugWorld(backgroundScope, answers = listOf(FakeAnswer(F1_LABEL_TEXT, text = """{"text":"120 W"}""")))
        val core = w.core
        core.start()
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        val image = Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888)
        val first = async { core.readLabelPhoto(image, byteArrayOf(1, 2)) }
        runCurrent()
        assertTrue(w.engine.calls.none { it.spec.mode != Mode.ONLY_ON_DEVICE })
        assertNotNull(core.sheetFlow.value).answer.complete(Decision.NOT_NOW)
        assertNull(first.await().answer)
        val second = async { core.readLabelPhoto(image, byteArrayOf(1, 2)) }
        runCurrent()
        assertTrue(w.engine.calls.none { it.spec.mode != Mode.ONLY_ON_DEVICE })
        assertNotNull(core.sheetFlow.value).answer.complete(Decision.SEND)
        assertNotNull(second.await().answer)
        assertTrue(w.engine.calls.single { it.spec.mode == Mode.ONLY_IN_CLOUD }.hadImage)
    }
}

package com.midknightltd.wherewattsgo.ui

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.core.app.ActivityOptionsCompat
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.*
import java.io.File
import kotlinx.coroutines.*
import kotlinx.serialization.json.jsonObject
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w411dp-h891dp")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class DeviceAnswerSweepScreenTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun stop() = scope.cancel()

    private fun open(screen: Screen, feature: String, id: String): String {
        val row = TestShared.cases(TestShared.fixture("device-answer-sweep.json"), "cases")
            .single { it.word("id") == id }
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, side = "ON_DEVICE", text = row.word("raw")!!)), online = false)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        if (screen == Screen.Hours) {
            for (name in listOf("Fan", "Light")) {
                Assert.assertTrue(world.core.saveThing(ThingUse(name, 150.0, hours = 8.0), name, "typed", "none", emptyMap(), null))
            }
        }
        rule.setContent {
            if (row.word("read") == "billphoto") {
                CompositionLocalProvider(
                    LocalActivityResultRegistryOwner provides camera,
                    LocalCameraAddress provides { _, file ->
                        photoFile = file
                        Uri.fromFile(file)
                    },
                ) { WhereWattsGoApp(world.core, initialScreen = screen) }
            } else WhereWattsGoApp(world.core, initialScreen = screen)
        }
        rule.waitForIdle()
        val args = row.getValue("args").jsonObject
        return args.word("text") ?: args.word("line").orEmpty()
    }

    private lateinit var photoFile: File
    private val camera = object : ActivityResultRegistryOwner {
        override val activityResultRegistry = object : ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
                photoFile.outputStream().use {
                    val bitmap = Bitmap.createBitmap(64, 48, Bitmap.Config.ARGB_8888)
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it)
                    bitmap.recycle()
                }
                dispatchResult(requestCode, Activity.RESULT_OK, Intent())
            }
        }
    }

    private fun awaitText(text: String) {
        rule.waitUntil(5_000) { rule.onAllNodes(hasText(text), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
    }

    private fun fieldContains(value: String) =
        rule.onAllNodes(hasSetTextAction() and hasText(value)).assertCountEquals(1)

    @Test fun labelAsksForTheValueItCouldNotKeep() {
        val label = open(Screen.Thing(), F2_LABEL, "wwg-label-08")
        rule.judgeTap(D("label_type"), scroll = true)
        rule.judgeFill(D("label_type"), label)
        rule.judgeTap(D("read_label"), scroll = true)
        awaitText(D("label_value_refused"))
        fieldContains("10")
        fieldContains("0.35")
    }

    @Test fun hourReadNamesTheDroppedItem() {
        val line = open(Screen.Hours, F3_HOURS, "wwg-hours-06")
        rule.judgeFill(D("hours_title"), line)
        rule.judgeTap(D("read_hours"), scroll = true)
        awaitText(D("hours_missing"))
        awaitText("Light 12 h")
        rule.onAllNodes(hasText("Fan"), useUnmergedTree = true).assertCountEquals(2)
    }

    @Test fun pastedBillFillsEnergyAndAsksForTotal() {
        val line = open(Screen.Bills(add = true), F4_BILL, "wwg-bill-02")
        rule.judgeTap(D("bill_paste"), scroll = true)
        rule.judgeFill(D("bill_paste"), line)
        rule.judgeTap(D("read_bill"), scroll = true)
        awaitText(D("required_fields"))
        fieldContains("389")
    }

    @Test fun billPhotoFillsEnergyAndTotalAndAsksForDates() {
        open(Screen.Bills(add = true), F4_BILL, "wwg-billphoto-06")
        rule.judgeTap(D("label_photo"), scroll = true)
        awaitText(D("required_fields"))
        fieldContains("412")
        fieldContains("68.40")
    }
}

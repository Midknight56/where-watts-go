package com.midknightltd.wherewattsgo.ui

import android.app.Activity
import android.content.Context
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
import androidx.test.core.app.ApplicationProvider
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ReadModelMissingTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    private val camera = object : ActivityResultRegistry(), ActivityResultRegistryOwner {
        override val activityResultRegistry: ActivityResultRegistry get() = this

        override fun <I, O> onLaunch(
            requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?,
        ) {
            val context = ApplicationProvider.getApplicationContext<Context>()
            val file = File(File(context.cacheDir, "export"), (input as Uri).lastPathSegment!!)
            val bitmap = Bitmap.createBitmap(64, 48, Bitmap.Config.ARGB_8888)
            file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
            bitmap.recycle()
            dispatchResult(requestCode, Activity.RESULT_OK, Intent())
        }
    }

    private fun open(
        screen: Screen, cloud: Boolean = false, answer: FakeAnswer? = null, checkFails: Boolean = false,
    ): DebugWorld {
        val device = FakeDeviceControl(DeviceStatus.DOWNLOADABLE).apply { statusCheckFails = checkFails }
        val world = DebugWorld(scope, device = device,
            world = FakeWorld(deviceAvailable = false), answers = listOfNotNull(answer))
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        assertTrue(world.core.saveThing(ThingUse("TV", 100.0, null, null, null, 1.0, 100.0),
            "tv", "typed", "none", emptyMap(), null))
        if (cloud) {
            world.core.answerEligibility(true, "US")
            world.core.setCloudHelp(true)
        }
        rule.setContent {
            CompositionLocalProvider(
                LocalActivityResultRegistryOwner provides camera,
                LocalCameraAddress provides { context, file ->
                    Uri.parse("content://${context.packageName}.copies/export/${file.name}")
                },
            ) {
                WhereWattsGoApp(world.core, initialScreen = screen)
            }
        }
        rule.waitForIdle()
        return world
    }

    private fun options(world: DebugWorld) {
        rule.onNodeWithText(S("gate.not_ready")).assertExists()
        rule.onNodeWithTag("model-type").assertIsEnabled()
        rule.onNodeWithTag("model-get").assertIsEnabled()
        rule.onNodeWithTag("model-cloud").assertDoesNotExist()
        assertEquals(DeviceStatus.DOWNLOADABLE, world.device.status)
        assertTrue(world.engine.calls.isEmpty())
    }

    private fun enabled(key: String) {
        rule.onNode(hasText(D(key)) and hasClickAction()).performScrollTo().assertIsDisplayed().assertIsEnabled()
    }

    private fun waitFor(matcher: SemanticsMatcher) {
        rule.waitUntil(5_000) {
            rule.waitForIdle()
            rule.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun approve(world: DebugWorld, feature: String, readKey: String, photo: Boolean = false) {
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
        rule.judgeTap(D(readKey), scroll = true)
        waitFor(hasTestTag("up-sheet"))
        assertTrue(world.engine.calls.isEmpty())
        if (photo) rule.onNodeWithTag("up-tick").performScrollTo().performClick()
        rule.judgeTap(S("up.send"), scroll = true)
        waitFor(hasText(S("chip.cloud")))
        val call = world.engine.calls.single()
        assertEquals(feature, call.spec.feature)
        assertEquals(Mode.ONLY_IN_CLOUD, call.spec.mode)
    }

    @Test fun billsKeepTheirControlsAndStayOnDeviceWhenCloudIsOpen() {
        val world = open(Screen.Bills(add = true), cloud = true)
        enabled("label_photo")
        rule.judgeTap(D("bill_paste"), scroll = true)
        rule.judgeFill(D("bill_paste"), "400 kWh")
        enabled("read_bill")
        options(world)
        rule.judgeTap(D("read_bill"), scroll = true)
        rule.onNodeWithText(D("no_model_bill")).assertExists()
        rule.onNodeWithTag("up-sheet").assertDoesNotExist()
        assertTrue(world.engine.calls.isEmpty())
    }

    @Test fun labelKeepsItsControlsAndOffersTypingWithoutAReadRoute() {
        val world = open(Screen.Thing())
        enabled("label_photo")
        rule.judgeTap(D("label_type"), scroll = true)
        rule.judgeFill(D("label_type"), "Lamp 60 W")
        enabled("read_label")
        options(world)
        rule.judgeTap(D("read_label"), scroll = true)
        rule.onNodeWithText(D("no_model_label")).assertExists()
        rule.onNodeWithText(D("label_value_refused")).assertDoesNotExist()
    }

    @Test fun ordinaryLabelReadAsksForPermissionBeforeSending() {
        val label = "A/C rated input 1,350 W"
        val answer = FakeAnswer(F2_LABEL, side = "IN_CLOUD",
            text = """{"watts":{"value":1350,"quote":"$label"},"volts":null,"amps":null,"kwh_per_year":null}""")
        val world = open(Screen.Thing(), cloud = true, answer = answer)
        rule.judgeTap(D("label_type"), scroll = true)
        rule.judgeFill(D("label_type"), label)
        approve(world, F2_LABEL, "read_label")
        rule.onNode(hasContentDescription(D("watts")) and hasText("1350")).assertExists()
    }

    @Test fun hoursKeepTheOrdinaryButtonWithoutAReadRoute() {
        val world = open(Screen.Hours)
        rule.judgeFill(D("hours_title"), "TV for 4 hours")
        enabled("read_hours")
        options(world)
        rule.judgeTap(D("read_hours"), scroll = true)
        rule.onNodeWithText(D("device_read_timeout")).assertDoesNotExist()
    }

    @Test fun ordinaryHoursReadAsksForPermissionBeforeSending() {
        val answer = FakeAnswer(F3_HOURS, side = "IN_CLOUD", text = """{"items":[{"thing_name":"TV","hours_per_day":4}]}""")
        val world = open(Screen.Hours, cloud = true, answer = answer)
        rule.judgeFill(D("hours_title"), "TV for 4 hours")
        approve(world, F3_HOURS, "read_hours")
        rule.onNodeWithText("TV 4 h").assertExists()
    }

    @Test fun failedCheckInHoursShowsTheCheckLineAndKeepsTyping() {
        open(Screen.Hours, checkFails = true)
        rule.onNodeWithText("Could not check the on device model. Try again.").assertExists()
        rule.onNodeWithText(S("gate.not_ready")).assertDoesNotExist()
        rule.onNodeWithTag("model-type").assertIsEnabled()
        rule.onNodeWithTag("model-get").assertDoesNotExist()
        rule.onNodeWithTag("model-cloud").assertDoesNotExist()
    }

    @Test fun failedCheckInHoursKeepsTheOrdinaryCloudRead() {
        val answer = FakeAnswer(F3_HOURS, side = "IN_CLOUD", text = """{"items":[{"thing_name":"TV","hours_per_day":4}]}""")
        val world = open(Screen.Hours, cloud = true, answer = answer, checkFails = true)
        assertTrue(world.core.gate.state.value is GateState.CheckFailed)
        rule.judgeFill(D("hours_title"), "TV for 4 hours")
        approve(world, F3_HOURS, "read_hours")
        rule.onNodeWithText("TV 4 h").assertExists()
    }

    @Test fun meterKeepsItsCameraAndDownloadsOnlyAfterATap() {
        val world = open(Screen.Meter)
        enabled("meter_snap")
        options(world)
        rule.onNodeWithTag("model-get").performScrollTo().performClick()
        rule.waitUntil(5_000) {
            rule.waitForIdle()
            world.core.gate.state.value is GateState.Ready
        }
        assertEquals(DeviceStatus.AVAILABLE, world.device.status)
        enabled("meter_snap")
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
    }

    @Test fun ordinaryMeterPhotoAsksForPermissionBeforeSending() {
        val answer = FakeAnswer(F5_METER, side = "IN_CLOUD", text = """{"digits":"1000","unit":"kWh"}""")
        val world = open(Screen.Meter, cloud = true, answer = answer)
        approve(world, F5_METER, "meter_snap", photo = true)
        rule.onNode(hasContentDescription(D("meter_value")) and hasText("1000")).assertExists()
    }
}

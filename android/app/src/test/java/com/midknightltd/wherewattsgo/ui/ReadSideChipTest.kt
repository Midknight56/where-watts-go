package com.midknightltd.wherewattsgo.ui

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.core.app.ActivityOptionsCompat
import androidx.test.core.app.ApplicationProvider
import java.io.File
import com.midknightltd.wherewattsgo.data.BillRecord
import com.midknightltd.wherewattsgo.data.F5_METER
import com.midknightltd.wherewattsgo.data.F6_RATES
import com.midknightltd.wherewattsgo.data.F7_CUTS
import com.midknightltd.wherewattsgo.data.F8_NOTE
import com.midknightltd.wherewattsgo.data.answerEligibility
import com.midknightltd.wherewattsgo.data.saveBill
import com.midknightltd.wherewattsgo.data.saveReading
import com.midknightltd.wherewattsgo.data.setCloudHelp
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.F2_LABEL
import com.midknightltd.wherewattsgo.data.F3_HOURS
import com.midknightltd.wherewattsgo.data.F4_BILL
import com.midknightltd.wherewattsgo.data.saveThing
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * After a read the screen says which side answered, with the same chip and words as the web, between the read button
 * and what the read filled in (25 Nov 2026: Android showed it only on Try it).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ReadSideChipTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun open(screen: Screen, feature: String, answer: String, owner: ActivityResultRegistry? = null,
        before: (DebugWorld) -> Unit = {}): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, side = "ON_DEVICE", text = answer)), online = false)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        assertTrue(world.core.saveThing(ThingUse("Fridge", 150.0, null, null, null, 8.0, 100.0), "thing-1", "typed", "none", emptyMap(), null))
        before(world)
        rule.setContent {
            if (owner == null) WhereWattsGoApp(world.core, initialScreen = screen)
            else CompositionLocalProvider(
                LocalCameraAddress provides { context, file -> android.net.Uri.parse("content://${context.packageName}.copies/export/${file.name}") },
                LocalActivityResultRegistryOwner provides
                    object : ActivityResultRegistryOwner { override val activityResultRegistry: ActivityResultRegistry = owner }) {
                WhereWattsGoApp(world.core, initialScreen = screen)
            }
        }
        rule.waitForIdle()
        return world
    }

    /** The chip is shown, whole, below the read button and above what the read filled in. */
    private fun chipBetween(readButton: String, after: String, name: String, words: String = S("chip.device")) {
        rule.waitUntil(5_000) { rule.onAllNodes(hasText(words), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        val chip = rule.onNode(hasText(words), useUnmergedTree = true)
        chip.performScrollTo().assertIsDisplayed()
        rule.waitForIdle()
        // The lowest of a name's places: a card's words may also still stand in the field they were typed in.
        fun top(m: SemanticsMatcher) = rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().maxOf { it.positionInRoot.y }
        val read = rule.onAllNodes(hasText(readButton), useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val here = top(hasText(words))
        // An empty [after]: nothing named follows on this screen.
        val next = if (after.isEmpty()) Float.MAX_VALUE else top(hasText(after, substring = true))
        assertTrue(read < here && here < next, "$name: \"$readButton\" at $read, chip at $here, \"$after\" at $next")
        CaptureKit.save(rule, "read-side/android-$name")
        val faults = CaptureKit.contrastProblems(rule)
        assertTrue(faults.isEmpty(), "$name: $faults")
    }

    private fun label(name: String) {
        open(Screen.Thing(), F2_LABEL, """{"watts":{"value":7.5,"quote":"Lamp rated 7.5 W"},"volts":null,"amps":null,"kwh_per_year":null}""")
        rule.judgeTap(D("label_type"), scroll = true)
        rule.judgeFill(D("label_type"), "Lamp rated 7.5 W")
        rule.judgeTap(D("read_label"), scroll = true)
        chipBetween(D("read_label"), D("thing_name"), "label-$name")
    }

    private fun hours(name: String) {
        open(Screen.Hours, F3_HOURS, """{"items":[{"thing_name":"Fridge","hours_per_day":10}]}""")
        rule.judgeFill(D("hours_title"), "fridge 10 hours")
        rule.judgeTap(D("read_hours"), scroll = true)
        chipBetween(D("read_hours"), "Fridge 10 h", "hours-$name")
    }

    private fun bill(name: String) {
        fun fact(value: String, quote: String) = """{"value":$value,"quote":"$quote"}"""
        open(Screen.Bills(add = true), F4_BILL, """{"period_start":${fact("\"2026-10-01\"", "From 2026-10-01")},"period_end":${fact("\"2026-10-31\"", "To 2026-10-31")},""" +
            """"kwh_billed":${fact("400", "Energy used 400 kWh")},"total_amount":${fact("150", "Total 150.00")},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}""")
        rule.judgeTap(D("bill_paste"), scroll = true)
        rule.judgeFill(D("bill_paste"), "From 2026-10-01 To 2026-10-31 Energy used 400 kWh Total 150.00")
        rule.judgeTap(D("read_bill"), scroll = true)
        chipBetween(D("read_bill"), D("bill_period_start"), "bill-$name")
    }

    private fun savedBill(world: DebugWorld, kind: String = "unknown") =
        assertTrue(world.core.saveBill(BillRecord("bill-1", "2026-10-01", "2026-10-31", 400.0, 15_000, kind = kind)))

    private fun cuts(name: String) {
        val line = "Please run it {{HOURS}} hours a day instead of {{HOURS_NOW}} to save {{SAVE_KWH}} and {{SAVE_MONEY}}."
        open(Screen.Cuts, F7_CUTS, """{"cuts":[{"thing_name":"Fridge","text":"$line"}]}""") { savedBill(it) }
        rule.judgeTap(D("write"), scroll = true)
        rule.waitUntil(5_000) { rule.onAllNodes(hasText("Please run it", substring = true)).fetchSemanticsNodes().isNotEmpty() }
        chipBetween("Fridge", "Please run it", "cuts-$name")
    }

    private fun note(name: String) {
        val body = """Hello, please check the bill dated {{BILL_DATE}} for account {{ACCOUNT}}.\n{{READINGS_TABLE}}\n{{NAME}}"""
        open(Screen.Note("bill-1", "estimated"), F8_NOTE, """{"subject":"Please check my bill","body":"$body"}""") {
            savedBill(it, "estimated")
            assertTrue(it.core.saveReading("2026-10-31", 1000.0))
        }
        rule.judgeFill(D("note_name"), "Alex")
        rule.judgeFill(D("note_account"), "12345")
        rule.judgeTap(D("write"), scroll = true)
        rule.waitUntil(5_000) { rule.onAllNodes(hasText("Hello, please check", substring = true)).fetchSemanticsNodes().isNotEmpty() }
        chipBetween("Please check my bill", "Hello, please check", "note-$name")
    }

    /** The camera in these tests: it writes a picture where the app asked for one, as a camera app does. */
    private val camera = object : ActivityResultRegistry() {
        override fun <I, O> onLaunch(requestCode: Int, contract: ActivityResultContract<I, O>, input: I, options: ActivityOptionsCompat?) {
            val context = ApplicationProvider.getApplicationContext<Context>()
            val file = File(context.cacheDir, "export").listFiles()!!.first { it.name.startsWith("watts-camera-") }
            file.outputStream().use { Bitmap.createBitmap(64, 48, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, it) }
            dispatchResult(requestCode, Activity.RESULT_OK, Intent())
        }
    }

    private fun meter(name: String) {
        open(Screen.Meter, F5_METER, """{"digits":"1000"}""", owner = camera)
        rule.judgeTap(D("meter_snap"), scroll = true)
        // The chip sits under the reading the photo filled in.
        chipBetween(D("meter_value"), "", "meter-$name")
    }

    private fun rates(name: String) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false),
            answers = listOf(FakeAnswer(F6_RATES, side = "IN_CLOUD", text = """{"cards":[{"topic":"energy_rate","quote":"Energy costs 25 cents per kWh."}]}""")))
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        world.core.answerEligibility(true, "US")
        world.core.setCloudHelp(true)
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = Screen.Rates) }
        rule.waitForIdle()
        rule.judgeTap(D("rates_paste"), scroll = true)
        rule.judgeFill(D("rates_paste"), "Energy costs 25 cents per kWh. The fixed charge is 9 dollars.")
        rule.judgeTap(D("read_schedule"), scroll = true)
        val send = hasText(S("up.send")) and hasClickAction()
        rule.waitUntil(5_000) { rule.onAllNodes(send).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(send).performScrollTo().performClick()
        rule.waitUntil(5_000) { world.core.workspace.value.cards.isNotEmpty() }
        rule.waitForIdle()
        chipBetween(D("rates_energy_rate"), "Energy costs 25 cents per kWh.", "rates-$name", S("chip.cloud"))
    }

    @Config(qualifiers = "w320dp-h760dp-night", fontScale = 2f) @Test fun cuts320Dark() = cuts("320-dark")
    @Config(qualifiers = "w390dp-h760dp-notnight", fontScale = 2f) @Test fun note390Light() = note("390-light")
    @Config(qualifiers = "w320dp-h760dp-notnight", fontScale = 2f) @Test fun meter320Light() = meter("320-light")
    @Config(qualifiers = "w390dp-h760dp-night", fontScale = 2f) @Test fun rates390Dark() = rates("390-dark")

    @Config(qualifiers = "w320dp-h760dp-notnight", fontScale = 2f) @Test fun label320Light() = label("320-light")
    @Config(qualifiers = "w390dp-h760dp-night", fontScale = 2f) @Test fun label390Dark() = label("390-dark")
    @Config(qualifiers = "w320dp-h760dp-night", fontScale = 2f) @Test fun hours320Dark() = hours("320-dark")
    @Config(qualifiers = "w390dp-h760dp-notnight", fontScale = 2f) @Test fun hours390Light() = hours("390-light")
    @Config(qualifiers = "w320dp-h760dp-notnight", fontScale = 2f) @Test fun bill320Light() = bill("320-light")
    @Config(qualifiers = "w390dp-h760dp-night", fontScale = 2f) @Test fun bill390Dark() = bill("390-dark")
}

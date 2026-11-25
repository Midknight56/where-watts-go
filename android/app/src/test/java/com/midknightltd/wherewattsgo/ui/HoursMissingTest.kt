package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.wherewattsgo.data.F3_HOURS
import com.midknightltd.wherewattsgo.data.saveThing
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.debug.FakeDeviceControl
import com.midknightltd.wherewattsgo.logic.TestShared
import com.midknightltd.wherewattsgo.logic.ThingUse
import kotlin.test.assertEquals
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

/** A thing the typed line names that got no hours ("fan all night") is shown and asked for, never silently left out. */
@RunWith(RobolectricTestRunner::class)
class HoursMissingTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install() }
    @After fun tearDown() { scope.cancel() }

    private fun read(line: String) {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(F3_HOURS, side = "ON_DEVICE", text = """{"items":[{"thing_name":"Fridge","hours_per_day":10}]}""")),
            online = false)
        runBlocking { world.core.start() }
        Seed.workspace(world.core)
        for ((id, name) in listOf("thing-1" to "Fridge", "thing-2" to "Fan")) {
            assertTrue(world.core.saveThing(ThingUse(name, 150.0, null, null, null, 8.0, 100.0), id, "typed", "none", emptyMap(), null))
        }
        rule.setContent { WhereWattsGoApp(world.core, initialScreen = Screen.Hours) }
        rule.waitForIdle()
        rule.judgeFill(D("hours_title"), line)
        rule.judgeTap(D("read_hours"), scroll = true)
        rule.waitUntil(5_000) { rule.onAllNodes(hasText("Fridge 10 h"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
    }

    private fun asked() = rule.onAllNodes(hasText("No hours read. Set them below."), useUnmergedTree = true).fetchSemanticsNodes().size

    @Test fun aNamedThingWithNoHoursIsAsked() {
        read("Fan all night, fridge 10 hours")
        assertEquals(1, asked())
    }

    @Test fun nothingIsAskedWhenEveryNamedThingHasHours() {
        read("fridge 10 hours")
        assertEquals(0, asked())
    }
}

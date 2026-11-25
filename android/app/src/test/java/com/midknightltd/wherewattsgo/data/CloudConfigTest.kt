package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.ai.FirebaseEngine
import com.midknightltd.hybridkit.ai.InstanceSpec
import com.midknightltd.hybridkit.core.DeviceOption
import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/**
 * Every feature's model settings build, and carry the feature's answer shape. The real engine builds these settings for
 * every call, on-device calls too. A phone walk (24 Nov 2026) led to three features whose shape could not be built:
 * label and bill (an empty-value choice) and rates (a pointer to a shared file). The fake model never builds them.
 */
@RunWith(RobolectricTestRunner::class)
class CloudConfigTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun everyFeatureBuildsItsSettingsWithItsAnswerShape() {
        val core = DebugWorld(scope).core
        val faults = wattsFeatureIds.mapNotNull { id ->
            val feature = core.router.feature(id)
            val spec = InstanceSpec(id, feature.mode, "gemini-3.5-flash-lite", DeviceOption.PREVIEW, answerSchema = feature.answerSchema)
            runCatching { checkNotNull(FirebaseEngine.cloudConfig(spec).toBuilder().responseJsonSchema) { "no answer shape is sent" } }
                .exceptionOrNull()?.let { "$id: ${it.message}" }
        }
        assertEquals(8, wattsFeatureIds.size, "all the app's features are checked")
        assertEquals(emptyList(), faults)
    }
}

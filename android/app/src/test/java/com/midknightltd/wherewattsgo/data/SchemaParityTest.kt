package com.midknightltd.wherewattsgo.data

import java.io.File
import kotlinx.serialization.json.*

import com.midknightltd.wherewattsgo.debug.DebugWorld
import com.midknightltd.wherewattsgo.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class SchemaParityTest {
    @Before fun setUp() = TestShared.install()

    @Test fun theWorkspaceShapeHasOnlyTheSharedFieldsAndRefusesInvalidData() {
        val expected = TestShared.cases(TestShared.fixture("sync-payloads/android.json"), "writes").first().getValue("data").jsonObject
        val schema = Json.parseToJsonElement(File(TestShared.dir, "schemas/workspace.schema.json").readText()).jsonObject
        val record = StoreJson.decodeFromJsonElement(WorkspaceRecord.serializer(), expected)
        val actual = StoreJson.encodeToJsonElement(WorkspaceRecord.serializer(), record).jsonObject
        assertEquals(schema.getValue("properties").jsonObject.keys, actual.keys)
        assertEquals(expected, assertIs<CloudShape.Result.Ok>(CloudShape.shape("workspace", actual)).data)
        for ((key, invalid) in mapOf("name" to JsonPrimitive(""), "revision" to JsonPrimitive(0), "id" to JsonPrimitive("bad"))) {
            assertIs<CloudShape.Result.Bad>(CloudShape.shape("workspace", JsonObject(actual + (key to invalid))))
        }
    }

}

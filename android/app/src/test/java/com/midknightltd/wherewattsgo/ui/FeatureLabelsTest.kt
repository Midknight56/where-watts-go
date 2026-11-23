package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.data.wattsFeatureIds
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlin.test.*

/** The feature ids are the answer schema names, the same on web, Android and iPhone, and the consent sheet and
 * ledger name each feature with its up.feature_<id> words from the shared tables. */
class FeatureLabelsTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun featureIdsAreTheAnswerSchemaNames() {
        assertEquals(
            setOf("f1_label_text", "f2_label", "f3_hours", "f4_bill", "f5_meter", "f6_rates", "f7_cuts", "f8_note"),
            wattsFeatureIds.toSet(),
        )
    }

    @Test fun eachFeatureShowsItsSharedLabel() {
        for (id in wattsFeatureIds) {
            val key = "up.feature_$id"
            assertNotEquals(key, S(key), key)
            assertEquals(S(key), featureWords(id), id)
        }
    }
}

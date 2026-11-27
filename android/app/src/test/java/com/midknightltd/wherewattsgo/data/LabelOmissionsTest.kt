package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.guard.LeftOut
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlinx.serialization.json.*

class LabelOmissionsTest {
    private val label = "Lamp rated 7.5 W"
    private val repaired = Json.parseToJsonElement(
        """{"watts":{"value":7.5,"quote":"$label"},"volts":null,"amps":null,"kwh_per_year":null}""",
    ).jsonObject

    @Test fun blankOmissionsAreLeftBlank() {
        val blanks = listOf("""{"value":null,"quote":""}""", "null", "\"\"", "\"  \"", """{"value":"  ","quote":null}""")
        for (raw in blanks) assertEquals(emptyList(), refused(raw), raw)
    }

    @Test fun omissionsWithContentAreStillRefused() {
        val values = listOf("""{"value":"120","quote":"rated 120"}""", """{"value":null,"quote":"rated 120"}""", "120")
        for (raw in values) assertEquals(listOf("volts"), refused(raw), raw)
    }

    private fun refused(raw: String): List<String> {
        val omission = LeftOut("/volts", Json.parseToJsonElement(raw))
        val checked = assertNotNull(WattsAnswer(answer = repaired, leftOut = listOf(omission)).checkedLabel(label).answer)
        val facts = checked.getValue("facts").jsonObject
        assertEquals(7.5, facts.getValue("watts").jsonObject.getValue("value").jsonPrimitive.double)
        assertEquals<JsonElement>(JsonNull, facts.getValue("volts"))
        return checked.getValue("refused").jsonArray.map { it.jsonPrimitive.content }
    }
}

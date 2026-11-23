package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test

class CardIdTest {
    @Test fun matchesEveryCrossPlatformGolden() {
        val fixture = TestShared.fixture("logic/card_ids.json")
        for (row in TestShared.cases(fixture, "cases")) {
            assertEquals(row.getValue("id").jsonPrimitive.content,
                cardId(row.getValue("source").jsonPrimitive.content,
                    row.getValue("topic").jsonPrimitive.content,
                    row.getValue("quote").jsonPrimitive.content))
        }
    }
}
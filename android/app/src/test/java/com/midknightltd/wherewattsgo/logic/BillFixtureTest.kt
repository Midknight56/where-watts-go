package com.midknightltd.wherewattsgo.logic

import kotlin.test.*

class BillFixtureTest {
    @Test fun allBills() {
        val cases = rows("ai/f4_bills.json")
        assertEquals(15, cases.size)
        for (case in cases) {
            assertEquals(case["expect"], checkBill(case.str("text"), case.obj("answer")), case.str("name"))
        }
    }
}

package com.midknightltd.wherewattsgo.logic

import com.midknightltd.wherewattsgo.data.*
import kotlinx.serialization.json.*
import kotlin.test.*

internal fun rows(file: String) = TestShared.cases(TestShared.fixture(file), "cases")
internal fun JsonObject.obj(key: String) = getValue(key).jsonObject
internal fun JsonObject.str(key: String) = getValue(key).jsonPrimitive.content
internal fun JsonObject.num(key: String) = getValue(key).jsonPrimitive.double

private fun domainFixtureRoundTrip(schema: String, raw: JsonObject): JsonObject = when (schema) {
    "workspace_fields.schema.json" -> JsonObject(mapOf("currency" to JsonPrimitive(
        Workspace(record = WorkspaceRecord("", name = "", createdAt = "", updatedAt = "", domainFields = raw)).currency)))
    "thing.schema.json" -> ThingRecord.from(raw).let { JsonObject(it.payload() + ("photo_local_id" to (it.photoLocalId?.let(::JsonPrimitive) ?: JsonNull))) }
    "bill.schema.json" -> BillRecord.from(raw).payload()
    "reading.schema.json" -> ReadingRecord.from(raw).let { JsonObject(it.payload() + ("photo_local_id" to (it.photoLocalId?.let(::JsonPrimitive) ?: JsonNull))) }
    "card.schema.json" -> CardRecord.from(raw).payload()
    else -> error(schema)
}

class WattsFixtureTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun sharedRecordsAndSavings() {
        for (case in rows("logic/bytes_text.json")) {
            assertEquals(case.str("expect"), bytesText(case["input"]!!.jsonPrimitive.long))
        }
        for (case in rows("logic/domain_records.json")) {
            assertEquals(case["record"], domainFixtureRoundTrip(case.str("schema"), case.obj("record")), case.str("name"))
        }
        val fixture = TestShared.fixture("logic/savings.json")
        val thing = ThingUse.from(fixture.obj("thing"))
        val bill = BillUse.from(fixture.obj("bill"))
        for (case in rows("logic/savings.json")) {
            val result = savings(thing, 30, allInRate(bill), case.obj("change")["watts"]?.jsonPrimitive?.double)
            if (case["expect"] == JsonNull) assertNull(result) else {
                val expected = case.obj("expect")
                val actual = assertNotNull(result)
                assertEquals(expected.num("kwh"), actual.kwh, 1e-9)
                assertEquals(expected.num("hours"), actual.hours)
                assertEquals(expected.num("hours_now"), actual.hoursNow)
                assertEquals(expected.str("shown"), formatWholeCost(assertNotNull(actual.cost), "USD"))
            }
        }
    }

    @Test fun goldenBill() {
        val fixture = TestShared.fixture("logic/savings.json")
        val ac = ThingUse.from(fixture.obj("thing"))
        val bill = BillUse.from(fixture.obj("bill"))
        assertEquals(Energy("watts", 1350.0, 5.4), energyPerDay(ac))
        assertEquals("watts", energyPerDay(ac.copy(volts = 120.0, amps = 10.0)).source)
        assertEquals(Energy("label_maximum", 1200.0, 4.8), energyPerDay(ac.copy(watts = null, volts = 120.0, amps = 10.0)))
        assertEquals(Energy("kwh_per_year", null, 1.0), energyPerDay(ac.copy(watts = null, yearly = 365.0)))
        assertEquals(Energy("unknown", null, null), energyPerDay(ac.copy(watts = null)))
        assertEquals(30, periodDays(bill.start, bill.end))
        assertEquals(2, periodDays("2028-02-28", "2028-03-01"))
        assertNull(periodDays("2026-02-29", "2026-03-01"))
        assertEquals(Rate(15000, 400.0), allInRate(bill))
        assertNull(allInRate(bill.copy(kwh = 0.0)))
        val under = splitBill(listOf(ac), bill)
        assertEquals("under", under.state)
        assertEquals(238.0, under.unexplained)
        assertEquals(Slice("A/C", 162.0, BillCost(15000, 400.0, 162.0)), under.slices.single())
        assertEquals("$61 of your $150", formatBillShare(under.slices.single().cost!!, "USD"))
        assertEquals("Your list explains 162 of 400 kWh.", splitLine(under))
        val over = splitBill(List(3) { ac }, bill)
        assertEquals("over", over.state)
        assertEquals(486.0, over.explained)
        assertNull(over.unexplained)
        assertEquals("Your list adds up to 486 kWh. The bill shows 400 kWh.", splitLine(over))
        assertEquals("no_bill", splitBill(listOf(ac), null).state)
        assertEquals(Slice("A/C", 5.4, null), splitBill(listOf(ac), null).slices.single())
        assertEquals("exact", splitBill(listOf(ac), bill.copy(kwh = 162.0)).state)
    }
}

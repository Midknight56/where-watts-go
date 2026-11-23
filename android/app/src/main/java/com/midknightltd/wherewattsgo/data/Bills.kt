package com.midknightltd.wherewattsgo.data

import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

@Serializable
data class BillRecord(
    val id: String, val start: String, val end: String, val kwh: Double, val cents: Long,
    val fixed: Long? = null, val kind: String = "unknown", val previous: Double? = null,
    val current: Double? = null, val quotes: Map<String, String> = emptyMap(),
    val accountNumber: String? = null, val customerName: String? = null, val serviceAddress: String? = null,
    val billText: String? = null, val photoLocalId: String? = null,
    val revision: Int = 1, val source: String = "typed",
) {
    val use: BillUse get() = BillUse(start, end, kwh, cents)
    internal val privateValues: List<String> get() =
        listOfNotNull(accountNumber, customerName, serviceAddress, billText, photoLocalId)
            .map(String::trim).filter(String::isNotEmpty)

    internal fun payload() = buildJsonObject {
        put("id", id)
        put("period_start", start)
        put("period_end", end)
        put("kwh_billed", jsonNumber(kwh))
        put("total_amount", cents)
        put("fixed_charges", fixed?.let(::JsonPrimitive) ?: JsonNull)
        put("reading_kind", kind)
        put("prev_reading", jsonNumber(previous))
        put("curr_reading", jsonNumber(current))
        // A photo or pasting may include personal details we do not have as separate fields.
        val safe = if (photoLocalId != null || billText != null) emptyMap() else quotes.filter { (field, quote) ->
            field in billFields && privateValues.none { quote.contains(it, ignoreCase = true) }
        }
        put("quotes", JsonObject(safe.mapValues { JsonPrimitive(it.value) }))
        put("split", JsonNull)
    }

    companion object {
        fun from(o: JsonObject): BillRecord {
            val use = BillUse.from(o)
            return BillRecord(o.word("id").orEmpty(), use.start, use.end, use.kwh, use.cents,
                o.atom("fixed_charges")?.longOrNull, o.word("reading_kind") ?: "unknown",
                o.number("prev_reading"), o.number("curr_reading"), o.quotes())
        }
    }
}

fun Core.saveBill(bill: BillRecord): Boolean {
    if (bill.id.isBlank() || "/" in bill.id || periodDays(bill.start, bill.end) == null ||
        !bill.kwh.isFinite() || bill.kwh < 0 || bill.cents !in -MAX_SAFE_INTEGER..MAX_SAFE_INTEGER ||
        bill.fixed?.let { it !in -MAX_SAFE_INTEGER..MAX_SAFE_INTEGER } == true ||
        bill.kind !in readingKinds || listOfNotNull(bill.previous, bill.current).any { !it.isFinite() || it < 0 } ||
        bill.previous != null && bill.current != null && bill.current < bill.previous) return false
    return save({ workspace ->
        if (workspace.record == null) return@save null
        val old = workspace.bills[bill.id]
        workspace.copy(bills = workspace.bills + (bill.id to bill.copy(revision = (old?.revision ?: 0) + 1)))
    }, "bills/${bill.id}").also { saved ->
        if (saved) telemetry.log("bill_add", mapOf("source" to bill.source, "kind" to bill.kind))
    }
}

val Workspace.latestBill: BillRecord? get() = bills.values.maxWithOrNull(compareBy({ it.end }, { it.id }))
val Workspace.currency: String get() = record?.domainFields?.word("currency") ?: "USD"
fun Core.wattsSplit(bill: BillRecord? = workspace.value.latestBill): BillSplit =
    splitBill(workspace.value.things.values.sortedWith(compareBy({ it.at }, { it.id })).map { it.use }, bill?.use)

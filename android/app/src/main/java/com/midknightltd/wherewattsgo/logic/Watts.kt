package com.midknightltd.wherewattsgo.logic

import com.midknightltd.wherewattsgo.ui.S
import java.math.RoundingMode
import java.text.NumberFormat
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Currency
import java.util.Locale
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import kotlin.math.abs

internal const val MAX_SAFE_INTEGER = 9_007_199_254_740_991L
internal val EPSILON = Math.ulp(1.0)

@Serializable
data class ThingUse(
    val name: String,
    val watts: Double? = null,
    val volts: Double? = null,
    val amps: Double? = null,
    val yearly: Double? = null,
    val hours: Double = 0.0,
    val duty: Double = 100.0,
) {
    companion object {
        fun from(o: JsonObject) = ThingUse(o.word("name").orEmpty(), o.number("watts"), o.number("volts"),
            o.number("amps"), o.number("kwh_per_year"), o.number("hours_per_day") ?: 0.0, o.number("duty_percent") ?: 100.0)
    }
}

data class BillUse(val start: String, val end: String, val kwh: Double, val cents: Long) {
    companion object {
        fun from(o: JsonObject) = BillUse(o.word("period_start").orEmpty(), o.word("period_end").orEmpty(),
            o.number("kwh_billed") ?: 0.0, o.atom("total_amount")?.longOrNull ?: 0)
    }
}
data class Energy(val source: String, val watts: Double?, val kwh: Double?)
data class Rate(val cents: Long, val kwh: Double)
data class BillCost(val cents: Long, val kwh: Double, val share: Double)
data class Slice(val name: String, val kwh: Double, val cost: BillCost?)
data class BillSplit(
    val state: String,
    val explained: Double,
    val billed: Double?,
    val unexplained: Double?,
    val slices: List<Slice>,
)
data class Savings(val kwh: Double, val cost: BillCost?, val hours: Double, val hoursNow: Double) {
    companion object {
        internal fun from(o: JsonObject) = Savings(o.number("kwh")!!, (o["cost"] as? JsonObject)?.let {
            BillCost(it.atom("total_cents")!!.long, it.number("kwh")!!, it.number("share_kwh")!!)
        }, o.number("hours")!!, o.number("hours_now")!!)
    }
}

private fun daily(watts: Double, hours: Double, duty: Double) = watts * hours * duty / 100_000
fun energyPerDay(thing: ThingUse): Energy = with(thing) {
    when {
        watts != null -> Energy("watts", watts, daily(watts, hours, duty))
        volts != null && amps != null -> Energy("label_maximum", volts * amps, daily(volts * amps, hours, duty))
        yearly != null -> Energy("kwh_per_year", null, yearly / 365)
        else -> Energy("unknown", null, null)
    }
}

fun isCalendarDate(date: String): Boolean =
    Regex("""[0-9]{4}-[0-9]{2}-[0-9]{2}""").matches(date) && runCatching { LocalDate.parse(date) }.isSuccess

fun periodDays(start: String, end: String): Int? =
    if (start < end && isCalendarDate(start) && isCalendarDate(end))
        ChronoUnit.DAYS.between(LocalDate.parse(start), LocalDate.parse(end)).toInt()
    else null

fun allInRate(bill: BillUse): Rate? = if (bill.kwh <= 0) null else Rate(bill.cents, bill.kwh)

fun formatWholeCost(cost: BillCost, currency: String, locale: Locale = Locale.US): String =
    NumberFormat.getCurrencyInstance(locale).apply {
        this.currency = Currency.getInstance(currency)
        minimumFractionDigits = 0
        maximumFractionDigits = 0
        roundingMode = RoundingMode.HALF_UP
    }.format(cost.cents / 100.0 * (cost.share / cost.kwh))

fun formatBillShare(cost: BillCost, currency: String, locale: Locale = Locale.US): String =
    S("bill_share", "share" to formatWholeCost(cost, currency, locale),
        "total" to formatWholeCost(cost.copy(share = cost.kwh), currency, locale))

/** A number as it stands in an edit field: no grouping, no rounding, and "600" rather than "600.0". */
fun fieldNumber(value: Double): String = java.math.BigDecimal.valueOf(value).stripTrailingZeros().toPlainString()

fun wattsNumber(value: Double, locale: Locale = Locale.US): String = NumberFormat.getNumberInstance(locale).apply {
    maximumFractionDigits = 2
    roundingMode = RoundingMode.HALF_UP
}.format(value)

fun splitBill(things: List<ThingUse>, bill: BillUse?): BillSplit {
    val days = if (bill == null) 1 else requireNotNull(periodDays(bill.start, bill.end))
    val rate = bill?.let(::allInRate)
    val slices = things.mapNotNull { thing ->
        val kwh = (energyPerDay(thing).kwh ?: return@mapNotNull null) * days
        Slice(thing.name, kwh, rate?.let { BillCost(it.cents, it.kwh, kwh) })
    }
    val explained = slices.sumOf { it.kwh }
    val difference = bill?.let { it.kwh - explained } ?: 0.0
    val tolerance = EPSILON * maxOf(explained, bill?.kwh ?: 0.0) * maxOf(1, slices.size)
    val state = when {
        bill == null -> "no_bill"
        difference < -tolerance -> "over"
        difference > tolerance -> "under"
        else -> "exact"
    }
    return BillSplit(state, explained, bill?.kwh, difference.takeIf { state == "under" }, slices)
}

fun splitLine(split: BillSplit, locale: Locale = Locale.US): String? {
    val billed = split.billed?.let { wattsNumber(it, locale) } ?: return null
    val listed = wattsNumber(split.explained, locale)
    return when (split.state) {
        "over" -> S("split_over", "listed" to listed, "billed" to billed)
        "under" -> S("split_explains", "explained" to listed, "billed" to billed)
        else -> null
    }
}

fun sliceLine(split: BillSplit, slice: Slice, currency: String): String {
    val energy = S("energy_kwh", "kwh" to wattsNumber(slice.kwh))
    val cost = slice.cost ?: return energy
    val shown = if (split.state == "over") S("bill_share_over", "share" to formatWholeCost(cost, currency))
        else formatBillShare(cost, currency)
    return S("bill_amount", "energy" to energy, "money" to shown)
}

fun savings(thing: ThingUse, days: Int, rate: Rate?, lowerWatts: Double? = null): Savings? {
    val current = energyPerDay(thing).watts ?: return null
    val watts = lowerWatts ?: current
    if (days <= 0 || !watts.isFinite() || watts <= 0 || watts > current) return null
    val hours = if (lowerWatts == null) maxOf(0.0, thing.hours - 1) else thing.hours
    val dailySaved = if (lowerWatts == null) daily(watts, thing.hours - hours, thing.duty)
        else daily(current - watts, hours, thing.duty)
    val kwh = dailySaved * days
    return Savings(kwh, rate?.let { BillCost(it.cents, it.kwh, kwh) }, hours, thing.hours)
}

internal fun JsonObject.atom(key: String) = (get(key) as? JsonPrimitive)?.takeUnless { it == JsonNull }
internal fun JsonObject.word(key: String) = atom(key)?.takeIf { it.isString }?.content
internal fun JsonObject.number(key: String) = atom(key)?.takeUnless { it.isString }?.doubleOrNull?.takeIf { it.isFinite() }
internal fun jsonNumber(value: Double?): JsonElement = when {
    value == null -> JsonNull
    value.toLong().toDouble() == value -> JsonPrimitive(value.toLong())
    else -> JsonPrimitive(value)
}

internal fun failure(reason: String) = buildJsonObject {
    put("ok", false)
    put("reason", reason)
}

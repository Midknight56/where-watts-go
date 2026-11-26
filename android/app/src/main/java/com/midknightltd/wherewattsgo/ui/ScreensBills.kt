package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import com.midknightltd.hybridkit.gate.GateState
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull
import java.math.BigDecimal
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

@Composable
internal fun BillsScreen(core: Core, nav: NavState, add: Boolean) {
    val ws by core.workspace.collectAsState()
    if (add) {
        BillEditor(core, nav)
        return
    }
    ScreenFrame(D("bills_title")) {
        PillButton(D("add_bill"), primary = true, onClick = { nav.to(Screen.Bills(add = true)) })
        if (ws.bills.isEmpty()) WattsText(D("no_bills"))
        // Rates sit here, as on web and iPhone (Home has no Rates button).
        ListCard { ListRow(D("rates_title"), lead = "receipt_long", leadTint = Tokens.p.accent, onClick = { nav.to(Screen.Rates) }) }
        for (bill in ws.bills.values.sortedByDescending { it.end }) {
            CardBox {
                androidx.compose.foundation.layout.Column(verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(Tokens.gap)) {
                    WattsText(shownPeriod(bill.start, bill.end), bold = true)
                    WattsText(D("bill_amount", "energy" to D("energy_kwh", "kwh" to wattsNumber(bill.kwh)),
                        "money" to shownCents(bill.cents, ws.currency)))
                    PillButton(D("split_action"), primary = false, onClick = { nav.to(Screen.Split(bill.id)) })
                    PillButton(D("bill_check_title"), primary = false, onClick = { nav.to(Screen.BillCheck(bill.id)) })
                }
            }
        }
    }
}

private fun shownCents(cents: Long, code: String) = NumberFormat.getCurrencyInstance(Locale.US).apply {
    currency = Currency.getInstance(code)
    minimumFractionDigits = 2
    maximumFractionDigits = 2
}.format(BigDecimal.valueOf(cents, 2))

@Composable
private fun BillEditor(core: Core, nav: NavState) {
    val gate by core.gate.state.collectAsState()
    var periodStart by rememberSaveable { mutableStateOf("") }
    var periodEnd by rememberSaveable { mutableStateOf("") }
    var energy by rememberSaveable { mutableStateOf("") }
    var total by rememberSaveable { mutableStateOf("") }
    var fixed by rememberSaveable { mutableStateOf("") }
    var previous by rememberSaveable { mutableStateOf("") }
    var current by rememberSaveable { mutableStateOf("") }
    var kind by rememberSaveable { mutableStateOf("unknown") }
    var name by rememberSaveable { mutableStateOf("") }
    var account by rememberSaveable { mutableStateOf("") }
    var address by rememberSaveable { mutableStateOf("") }
    var raw by rememberSaveable { mutableStateOf("") }
    var paste by rememberSaveable { mutableStateOf(false) }
    var form by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var noticeKey by remember { mutableStateOf<String?>(null) }
    var extracted by remember { mutableStateOf<BillRecord?>(null) }
    var photo by remember { mutableStateOf<WattsPhoto?>(null) }
    var side by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    fun read(text: String, image: WattsPhoto?) {
        scope.launch {
            busy = true
            try {
                side = null
                val answer = core.readBill(text, image?.bitmap, image?.jpeg?.size ?: 0)
                val checked = answer.answer
                val row = (checked?.get("bill") as? JsonObject)?.let(BillRecord::from)
                // A refused read still fills the fields that passed; with none, the form is left as it was.
                val got = (checked?.get(if (row != null) "bill" else "partial") as? JsonObject)
                    ?.takeIf { (it["quotes"] as? JsonObject)?.isEmpty() == false }
                photo = image
                extracted = row
                side = answer.side?.name?.lowercase().takeIf { got != null }
                form = true
                if (got != null) {
                    fun words(key: String) = (got[key] as? JsonPrimitive)?.takeIf { it.isString }?.content.orEmpty()
                    fun figure(key: String) = (got[key] as? JsonPrimitive)?.doubleOrNull?.let(::fieldNumber).orEmpty()
                    fun money(key: String) = (got[key] as? JsonPrimitive)?.longOrNull
                        ?.let { BigDecimal.valueOf(it, 2).toPlainString() }.orEmpty()
                    periodStart = words("period_start")
                    periodEnd = words("period_end")
                    energy = figure("kwh_billed")
                    total = money("total_amount")
                    fixed = money("fixed_charges")
                    previous = figure("prev_reading")
                    current = figure("curr_reading")
                    kind = words("reading_kind").ifEmpty { "unknown" }
                }
                noticeKey = when {
                    checked?.word("reason") == "period" -> "bill_period_check"
                    checked?.word("reason") == "reading_order" -> "bill_reading_order"
                    got == null -> "no_model_bill"
                    row == null -> "required_fields"
                    else -> checked.word("flag")
                }
            } finally { busy = false }
        }
    }

    val take = rememberWattsCamera { captured ->
        if (captured == null) { form = true; noticeKey = "no_model_bill" } else read("", captured)
    }
    fun save() {
        val kwh = energy.toDoubleOrNull()
        val cents = toCents(total.trim())
        val fixedCents = toCents(fixed.trim())
        val prior = previous.toDoubleOrNull()
        val now = current.toDoubleOrNull()
        noticeKey = when {
            periodDays(periodStart, periodEnd) == null -> "bill_period_check"
            now != null && prior != null && now < prior -> "bill_reading_order"
            kwh == null || cents == null || (fixed.isNotBlank() && fixedCents == null) ||
                (previous.isNotBlank() && prior == null) || (current.isNotBlank() && now == null) -> "required_fields"
            else -> null
        }
        if (noticeKey == null && kwh != null && cents != null) {
            val localPhoto = photo?.let { core.keepWattsPhoto(it.jpeg) }
            val bill = BillRecord(core.newId(), periodStart, periodEnd, kwh, cents, fixedCents, kind, prior, now,
                quotes = extracted?.takeIf { it.start == periodStart && it.end == periodEnd && it.kwh == kwh &&
                    it.cents == cents && it.fixed == fixedCents && it.kind == kind && it.previous == prior && it.current == now
                }?.quotes.orEmpty(), accountNumber = account.ifBlank { null }, customerName = name.ifBlank { null },
                serviceAddress = address.ifBlank { null }, billText = raw.ifBlank { null }, photoLocalId = localPhoto,
                source = if (photo != null) "photo" else if (raw.isNotBlank()) "paste" else "typed")
            if (core.saveBill(bill)) nav.back() else {
                core.dropWattsPhoto(localPhoto)
                noticeKey = "required_fields"
            }
        }
            }
    ScreenFrame(D("add_bill"), onBack = { nav.back() },
        bottom = if (form) ({ PillButton(D("save"), primary = true, onClick = { save() }) }) else null) {
        WattsText(D("bill_on_device"))
        PillButton(D("label_photo"), primary = false, enabled = !busy, onClick = take)
        PillButton(D("bill_paste"), primary = false, enabled = !busy, onClick = { paste = true })
        PillButton(D("bill_type"), primary = false, enabled = !busy, onClick = { form = true })
        if (paste) {
            WattsField(D("bill_paste"), raw, { raw = it })
            PillButton(D("read_bill"), primary = false, enabled = !busy && raw.isNotBlank(), onClick = { read(raw, null) })
        }
        if (busy) WattsText(S("common.reading"))
        noticeKey?.let { ErrorLine(D(it)) }
        if (gate !is GateState.Ready) ReadModelMissing(core, gate) { form = true }
        side?.let { SourceChip(it) }
        if (form && !busy) {
            photo?.let { WattsPhotoPreview(it, D("label_photo")) }
            val dateHint = D("date_hint")
            WattsField(D("bill_period_start"), periodStart, { periodStart = it }, dateHint)
            WattsField(D("bill_period_end"), periodEnd, { periodEnd = it }, dateHint)
            WattsField(D("bill_energy"), energy, { energy = it }, numeric = true)
            WattsField(D("bill_total"), total, { total = it }, numeric = true)
            WattsField(D("bill_fixed"), fixed, { fixed = it }, numeric = true)
            ChoiceRow(D("bill_reading_kind"), billKindWords.map { (key, words) -> key to D(words) },
                selected = kind, onSelect = { kind = it })
            WattsField(D("bill_previous_reading"), previous, { previous = it }, numeric = true)
            WattsField(D("bill_current_reading"), current, { current = it }, numeric = true)
            WattsField(D("note_name"), name, { name = it })
            WattsField(D("note_account"), account, { account = it })
            WattsField(D("service_address"), address, { address = it })
            extracted?.quotes?.values?.forEach { WattsText(it) }
        }
    }
}

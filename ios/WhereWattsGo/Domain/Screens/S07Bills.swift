import SwiftUI
import HybridKit
import WhereWattsGoLogic

struct WattsBills: View {
  var add = false
  var existing: BillRecord?
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  var body: some View {
    if add || existing != nil {
      WattsBillEntry(existing: existing, local: existing.map { app.wattsBillPrivate($0.id) } ?? WattsBillPrivate())
    } else {
      let strings = app.wattsRules.domain?.strings
      WattsPage(title: S.t("bills_title"), id: "S07") {
        WattsAction(key: "add_bill", id: "S07.add", style: .main) { nav.open(.addBill) }
        ForEach(app.wattsBills, id: \.id) { bill in
          WattsCard {
            let period = strings.flatMap { try? formatBillPeriod(bill.bill.use, strings: $0) }
            WattsRow(title: period ?? S.t("bill_period_check"),
                     detail: S.t("bill_amount", [
                       "energy": S.t("energy_kwh", ["kwh": WattsFormat.number(bill.bill.use.kwhBilled)]),
                       "money": WattsFormat.amount(bill.bill.use.totalAmount, currency: app.wattsCurrency)
                     ]), action: { nav.open(.billCheck(bill.id)) })
          }
        }
        if app.wattsBills.isEmpty { WattsMessage(key: "no_bills") }
        WattsAction(key: "rates_title", id: "S07.rates") { nav.open(.rates) }
      }
    }
  }
}

private struct WattsBillEntry: View {
  private enum Entry { case paste, type }
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  let existing: BillRecord?
  @State private var details: WattsBillPrivate
  @State private var form: WattsBillDraft
  @State private var entry: Entry?
  @State private var busy = false
  @State private var warning: String?
  @State private var side: SourceChip.Side?
  @State private var flag: String?
  @State private var showPrivate = false
  @State private var showOptional = false
  @State private var confirmDelete = false

  init(existing: BillRecord?, local: WattsBillPrivate) {
    self.existing = existing
    _details = State(initialValue: local)
    _form = State(initialValue: WattsBillDraft(existing.map { PartialBill($0.bill) }, quotes: local.quotes))
    _entry = State(initialValue: existing == nil ? nil : .type)
  }

  var body: some View {
    let notice = app.wattsReadNotice(.bill)
    WattsPage(title: S.t(existing == nil ? "add_bill" : "bills_title"), id: "S07", close: nav.back) {
      WattsMessage(key: "bill_on_device")
      if entry == nil || entry == .paste {
        if app.gateState == .ready {
          if entry == nil {
            WattsAction(key: "bill_paste", id: "S07.paste", style: .main) { entry = .paste }
          } else {
            WattsEditor(key: "bill_paste", id: "S07.text", text: $details.billText)
            WattsAction(key: "read_bill", id: "S07.read", style: .main,
                        held: busy || details.billText.isEmpty) {
              wattsDismissKeyboard()
              Task { await read() }
            }
          }
        }
        WattsAction(key: "bill_type", id: "S07.type", style: (app.gateState == .ready) ? .second : .main,
                    held: busy, action: typeBill)
        if let notice { WattsReadModelCard(notice: notice, id: "S07", held: busy, type: typeBill) }
      }
      if busy { ReadingMark(word: S.t("common.reading")) }
      if let warning { WattsMessage(key: warning, warning: true) }
      if let flag { WattsMessage(key: flag, warning: true) }
      if let side { SourceChip(side: side) }
      if entry == .type { fields }
    }
    .confirmationDialog(S.t("delete_record"), isPresented: $confirmDelete, titleVisibility: .visible) {
      Button(S.t("delete_record"), role: .destructive) {
        if let existing, app.deleteWattsRecord("bill", existing.id) {
          nav.back()
          nav.back()
        } else { warning = "err.save" }
      }
    }
  }

  private var fields: some View {
    Group {
      WattsField(key: "bill_period_start", id: "S07.start", text: $form.start, hint: "date_hint", keyboard: .numbersAndPunctuation)
      WattsField(key: "bill_period_end", id: "S07.end", text: $form.end, hint: "date_hint", keyboard: .numbersAndPunctuation)
      WattsField(key: "bill_energy", id: "S07.energy", text: $form.energy, keyboard: .decimalPad)
      WattsField(key: "bill_total", id: "S07.total", text: $form.total, keyboard: .numbersAndPunctuation)
      // A menu picker draws no label of its own, so the label sits above it as on every other field.
      VStack(alignment: .leading, spacing: T.space.snug) {
        Text(S.t("bill_reading_kind")).font(T.smallBold).foregroundStyle(T.p.secondText)
          .accessibilityIdentifier("S07.kind.label")
        Picker(S.t("bill_reading_kind"), selection: $form.kind) {
          Text(S.t("reading_kind_unknown")).tag(ReadingKind.unknown)
          Text(S.t("reading_kind_read")).tag(ReadingKind.read)
          Text(S.t("reading_kind_estimated")).tag(ReadingKind.estimated)
        }
        .accessibilityIdentifier("S07.kind")
      }
      DisclosureGroup(S.t("note_readings"), isExpanded: $showOptional) {
        WattsField(key: "bill_fixed", id: "S07.fixed", text: $form.fixed, keyboard: .numbersAndPunctuation)
        WattsField(key: "bill_previous_reading", id: "S07.previous", text: $form.previous, keyboard: .decimalPad)
        WattsField(key: "bill_current_reading", id: "S07.current", text: $form.current, keyboard: .decimalPad)
      }
      DisclosureGroup(S.t("device_form"), isExpanded: $showPrivate) {
        WattsField(key: "note_name", id: "S07.name", text: $details.customerName)
        WattsField(key: "note_account", id: "S07.account", text: $details.accountNumber)
        WattsField(key: "service_address", id: "S07.address", text: $details.serviceAddress)
      }
      WattsAction(key: "common.save", id: "S07.save", style: .main, action: save)
      if existing != nil {
        WattsAction(key: "delete_record", id: "S07.delete", style: .danger) { confirmDelete = true }
      }
    }
  }

  private func typeBill() {
    side = nil
    entry = .type
  }

  private func read() async {
    guard app.wattsReadNotice(.bill) == nil else { return }
    busy = true
    side = nil
    defer { busy = false }
    let answer = await app.readWattsBill(details.billText)
    if let answer, let fields = answer.value.bill.map(PartialBill.init) ?? answer.value.partial {
      form = WattsBillDraft(fields, quotes: fields.quotes)
      let refused = Set(answer.value.refused)
      let omitted = WattsDeviceAnswer.omittedFields(answer.leftOut ?? [])
      if answer.value.reason == .fields && fields.quotes.isEmpty && refused.isDisjoint(with: omitted) {
        warning = "no_model_bill"
      } else {
        warning = answer.value.reason.map(errorKey)
          ?? (refused.isEmpty || answer.value.flag != nil ? nil : "required_fields")
      }
      if !refused.isDisjoint(with: ["fixed_charges", "prev_reading", "curr_reading"]) { showOptional = true }
      flag = answer.value.flag
      side = fields.quotes.isEmpty ? nil : answer.chip
    } else {
      guard app.wattsReadNotice(.bill) == nil else { return }
      warning = "no_model_bill"
    }
    entry = .type
  }

  private func save() {
    wattsDismissKeyboard()
    let checked = form.checked(source: details.billText)
    guard let checked, checked.refused.isEmpty, let bill = checked.bill else {
      warning = checked?.reason.map(errorKey) ?? "required_fields"
      return
    }
    if checked.flag != nil && flag != checked.flag {
      flag = checked.flag
      return
    }
    let id = existing?.id ?? Dates.newId()
    if app.saveWattsBill(id: id, bill: bill, details: details) { nav.back() }
    else { warning = "err.save" }
  }

  private func errorKey(_ reason: BillCheck.Reason) -> String {
    switch reason {
    case .fields: "required_fields"
    case .period: "bill_period_check"
    case .readingOrder: "bill_reading_order"
    }
  }
}

struct WattsBillDraft {
  var start = ""
  var end = ""
  var energy = ""
  var total = ""
  var fixed = ""
  var kind: ReadingKind = .unknown
  var previous = ""
  var current = ""
  var original: PartialBill?
  var quotes: [String: String]

  init(_ bill: PartialBill?, quotes: [String: String]) {
    self.quotes = quotes
    guard let bill else { return }
    original = bill
    start = bill.periodStart ?? ""
    end = bill.periodEnd ?? ""
    energy = bill.kwhBilled.map(WattsFormat.input) ?? ""
    total = bill.totalAmount.map { WattsFormat.input(Double($0) / 100) } ?? ""
    fixed = bill.fixedCharges.map { WattsFormat.input(Double($0) / 100) } ?? ""
    previous = bill.previousReading.map(WattsFormat.input) ?? ""
    current = bill.currentReading.map(WattsFormat.input) ?? ""
    kind = bill.readingKind
  }

  func checked(source: String) -> BillCheck? {
    let start = start.trimmingCharacters(in: .whitespacesAndNewlines)
    let end = end.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !start.isEmpty, !end.isEmpty else { return nil }
    let startQuote = start == original?.periodStart ? quotes["period_start"] ?? start : start
    let endQuote = end == original?.periodEnd ? quotes["period_end"] ?? end : end
    let kindQuote = kind == original?.readingKind ? quotes["reading_kind"] ?? kind.rawValue : kind.rawValue
    let kwh = fact("kwh_billed", energy, original?.kwhBilled)
    let amount = fact("total_amount", total, original?.totalAmount.map { Double($0) / 100 })
    let charges = fact("fixed_charges", fixed, original?.fixedCharges.map { Double($0) / 100 })
    let before = fact("prev_reading", previous, original?.previousReading)
    let after = fact("curr_reading", current, original?.currentReading)
    guard (fixed.isEmpty || charges != nil), (previous.isEmpty || before != nil), (current.isEmpty || after != nil) else { return nil }
    let answer = BillAnswer(periodStart: Quoted(value: start, quote: startQuote), periodEnd: Quoted(value: end, quote: endQuote),
                            kwhBilled: kwh, totalAmount: amount, fixedCharges: charges,
                            readingKind: Quoted(value: kind, quote: kindQuote), previousReading: before, currentReading: after)
    let quotes = [startQuote, endQuote, kindQuote] + [kwh, amount, charges, before, after].compactMap { $0?.quote }
    return checkBill(text: ([source] + quotes).joined(separator: "\n"), answer: answer)
  }

  private func fact(_ key: String, _ input: String, _ previous: Double?) -> Quoted<Double>? {
    guard let value = WattsFormat.parse(input) else { return nil }
    return Quoted(value: value, quote: value == previous ? quotes[key] ?? input : input)
  }
}

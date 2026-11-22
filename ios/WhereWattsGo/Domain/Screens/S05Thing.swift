import SwiftUI
import WhereWattsGoLogic

struct WattsThingScreen: View {
  let thing: WattsThing
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var edit: WattsThingInput?
  @State private var failed = false
  @State private var confirmDelete = false

  var body: some View {
    WattsPage(title: thing.name, id: "S05", close: nav.back) {
      if edit != nil {
        WattsThingForm(prefix: "S05", input: Binding(get: { edit ?? WattsThingInput(thing) }, set: { edit = $0 }))
        WattsAction(key: "common.save", id: "S05.save", style: .main) {
          wattsDismissKeyboard()
          if let next = edit?.record(rules: app.wattsRules), app.saveWattsThing(next) {
            failed = false
            edit = nil
          } else { failed = true }
        }
        WattsAction(key: "common.cancel", id: "S05.cancel") { edit = nil; failed = false }
      } else {
        facts
        WattsAction(key: "edit", id: "S05.edit", style: .main) { edit = WattsThingInput(thing) }
        WattsAction(key: "common.delete", id: "S05.delete", style: .danger) { confirmDelete = true }
      }
      if failed { WattsMessage(key: "required_fields", warning: true) }
    }
    .confirmationDialog(S.t("common.delete"), isPresented: $confirmDelete, titleVisibility: .visible) {
      Button(S.t("common.delete"), role: .destructive) {
        if app.deleteWattsRecord("thing", thing.id) { nav.back() }
        else { failed = true }
      }
    }
  }

  private var source: String {
    switch thing.source {
    case .label: "source_label"
    case .typed: "source_typed"
    case .typical: "source_typical"
    }
  }

  private var facts: some View {
    WattsCard {
      WattsMessage(key: source)
      let use = energyPerDay(thing.use)
      if use.source == .labelMaximum {
        WattsMessage(key: "label_maximum")
        value(use.watts, key: "watts_value", quote: nil)
      }
      let citation = typicalCitation
      value(thing.watts, key: "watts_value", quote: citation == nil ? thing.quotes["watts"] : nil)
      if let (source, quote) = citation {
        WattsTypicalCitation(source: source, quote: quote)
      }
      value(thing.volts, key: "volts_value", quote: thing.quotes["volts"])
      value(thing.amps, key: "amps_value", quote: thing.quotes["amps"])
      value(thing.kwhPerYear, key: "year_value", quote: thing.quotes["kwh_per_year"])
      WattsRow(title: S.t("hours_per_day"), detail: S.t("hour_value", ["hours": WattsFormat.number(thing.hoursPerDay)]))
      WattsRow(title: S.t("duty_percent"), detail: S.t("percent_value", ["percent": WattsFormat.number(thing.dutyPercent)]))
      if let bill = app.wattsBills.first, let cost = (try? splitBill([thing.use], bill: bill.bill.use))?.slices.first?.cost {
        WattsRow(title: S.t("cost_month"), detail: formatWholeCost(cost, currency: app.wattsCurrency))
        WattsMessage(key: "estimate_notice")
      }
      if let data = app.wattsPhoto("thing", thing.id), let image = UIImage(data: data) {
        Image(uiImage: image).resizable().scaledToFit()
          .frame(maxHeight: T.size.photoPreview).accessibilityLabel(S.t("photo.added_label"))
      }
    }
  }

  private var typicalCitation: (TypicalSource, String)? {
    guard thing.source == .typical, let watts = thing.watts, let quote = thing.quotes["watts"],
          let table = app.wattsRules.typical(),
          let row = table.typicalRows().first(where: { $0.watts == watts && $0.quote == quote }),
          let source = table.source(for: row) else { return nil }
    return (source, row.quote)
  }

  @ViewBuilder private func value(_ value: Double?, key: String, quote: String?) -> some View {
    if let value {
      let text = S.t(key, ["value": WattsFormat.number(value)])
      Text(text).font(T.moneyBody)
      if let quote, quote != text { Text(quote).font(T.small).foregroundStyle(T.p.secondText) }
    }
  }
}

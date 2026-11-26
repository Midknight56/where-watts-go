import SwiftUI
import WhereWattsGoLogic

struct WattsThingInput {
  var name = ""
  var watts = ""
  var volts = ""
  var amps = ""
  var yearly = ""
  var hours = ""
  var duty = ""
  var source: WattsThing?

  init(_ thing: WattsThing? = nil) {
    guard let thing else { return }
    name = thing.name
    watts = thing.watts.map(WattsFormat.input) ?? ""
    volts = thing.volts.map(WattsFormat.input) ?? ""
    amps = thing.amps.map(WattsFormat.input) ?? ""
    yearly = thing.kwhPerYear.map(WattsFormat.input) ?? ""
    hours = WattsFormat.input(thing.hoursPerDay)
    duty = WattsFormat.input(thing.dutyPercent)
    source = thing
  }

  mutating func use(_ facts: LabelAnswer, side: WattsThing.Side) {
    var origin = source ?? WattsThing(name: name)
    origin.watts = facts.watts?.value
    origin.volts = facts.volts?.value
    origin.amps = facts.amps?.value
    origin.kwhPerYear = facts.kwhPerYear?.value
    origin.source = .label
    origin.side = side
    origin.quotes = [:]
    for (key, fact) in [("watts", facts.watts), ("volts", facts.volts), ("amps", facts.amps), ("kwh_per_year", facts.kwhPerYear)] {
      if let fact { origin.quotes[key] = fact.quote }
    }
    source = origin
    watts = origin.watts.map(WattsFormat.input) ?? ""
    volts = origin.volts.map(WattsFormat.input) ?? ""
    amps = origin.amps.map(WattsFormat.input) ?? ""
    yearly = origin.kwhPerYear.map(WattsFormat.input) ?? ""
  }

  func record(rules: WattsRules) -> WattsThing? {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name.count <= 120, let limits = rules.domain?.wattLimits else { return nil }
    let power = WattsFormat.parse(watts)
    let voltage = WattsFormat.parse(volts)
    let current = WattsFormat.parse(amps)
    let annual = WattsFormat.parse(yearly)
    let hours = hours.isEmpty ? 0 : WattsFormat.parse(hours)
    let duty = duty.isEmpty ? rules.duty(for: name).dutyPercent : WattsFormat.parse(duty)
    guard watts.isEmpty || power.map({ (limits.minimum...limits.maximum).contains($0) }) == true,
          volts.isEmpty || voltage.map({ $0 > 0 }) == true,
          amps.isEmpty || current.map({ $0 > 0 }) == true,
          yearly.isEmpty || annual.map({ $0 >= 0 }) == true,
          let hours, (0...24).contains(hours), let duty, (1...100).contains(duty) else { return nil }
    let use = ThingUse(name: name, watts: power, volts: voltage, amps: current, kwhPerYear: annual,
                       hoursPerDay: hours, dutyPercent: duty)
    guard energyPerDay(use).kwh?.isFinite == true else { return nil }

    var item = source ?? WattsThing(name: name)
    if item.watts != power || item.volts != voltage || item.amps != current || item.kwhPerYear != annual {
      item.source = .typed
      item.side = .none
      item.quotes = [:]
      for (key, value) in [("watts", watts), ("volts", volts), ("amps", amps), ("kwh_per_year", yearly)] where !value.isEmpty {
        item.quotes[key] = value
      }
    }
    item.name = name
    item.watts = power
    item.volts = voltage
    item.amps = current
    item.kwhPerYear = annual
    item.hoursPerDay = hours
    item.dutyPercent = duty
    return item
  }
}

struct WattsThingForm: View {
  var prefix: String
  @Binding var input: WattsThingInput
  var refusedLabelFields: [String] = []
  @State private var extras = false
  @Environment(AppModel.self) private var app

  var body: some View {
    WattsField(key: "thing_name", id: "\(prefix).name", text: $input.name)
    WattsField(key: "watts", id: "\(prefix).watts", text: $input.watts, keyboard: .decimalPad)
    WattsField(key: "hours_per_day", id: "\(prefix).hours", text: $input.hours, keyboard: .decimalPad)
    WattsField(key: "duty_percent", id: "\(prefix).duty", text: $input.duty, keyboard: .decimalPad)
    if let source = app.wattsRules.duty(for: input.name).source {
      Text(source).font(T.small).foregroundStyle(T.p.secondText)
    }
    DisclosureGroup(S.t("label_inputs"), isExpanded: $extras) {
      WattsField(key: "volts", id: "\(prefix).volts", text: $input.volts, keyboard: .decimalPad)
      WattsField(key: "amps", id: "\(prefix).amps", text: $input.amps, keyboard: .decimalPad)
      WattsField(key: "yearly_kwh", id: "\(prefix).yearly", text: $input.yearly, keyboard: .decimalPad)
    }
    .onChange(of: refusedLabelFields, initial: true) {
      if refusedLabelFields.contains(where: { $0 == "volts" || $0 == "amps" || $0 == "kwh_per_year" }) {
        extras = true
      }
    }
  }
}

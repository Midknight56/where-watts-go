import Foundation
import HybridKit
import WhereWattsGoLogic

nonisolated enum WattsDeviceAnswer {
  private static let labelUnits = [
    "/watts/value": ["W", "watt", "watts"],
    "/volts/value": ["V", "volt", "volts"],
    "/amps/value": ["A", "amp", "amps", "ampere", "amperes"],
    "/kwh_per_year/value": ["kWh", "kWh/year", "kWh/yr", "kWh per year"],
  ]
  private static let billUnits = [
    "/kwh_billed/value": ["kWh", "kilowatt hour", "kilowatt hours", "kilowatt-hour", "kilowatt-hours"],
    "/prev_reading/value": ["kWh"],
    "/curr_reading/value": ["kWh"],
    "/total_amount/value": ["$"],
    "/fixed_charges/value": ["$"],
  ]
  private static let hoursUnits = [
    "h", "hr", "hrs", "hour", "hours", "h/day", "hr/day", "hrs/day", "hour/day", "hours/day", "hours per day",
  ]

  static func deviceReader(feature: String, billText: String = "") -> DeviceValueReader? {
    switch feature {
    case "f2_label":
      return { path, text in
        guard let units = labelUnits[path] else { return nil }
        // Labels also use a decimal comma. Keep that reading within the field's own units.
        let field = path.split(separator: "/").first.map(String.init)
        let number = ValueReaders.number(text, allowedUnits: units) ?? field.flatMap { labelDecimal(in: text, field: $0) }
        return number.flatMap { $0.isFinite ? .number($0) : nil }
      }
    case "f3_hours":
      return { path, text in
        guard path.wholeMatch(of: #//items/[0-9]+/hours_per_day/#) != nil else { return nil }
        // Unit conversions that need the item's name are checked with its original row.
        return ValueReaders.number(text, allowedUnits: hoursUnits).map(JSONValue.number)
      }
    case "f4_bill":
      return { path, text in
        if path == "/period_start/value" || path == "/period_end/value" {
          return billDate(text, source: billText).map(JSONValue.string)
        }
        return billNumber(path, text).map(JSONValue.number)
      }
    default:
      return nil
    }
  }

  private static func billNumber(_ path: String, _ text: String, quote: String = "") -> Double? {
    guard let units = billUnits[path] else { return nil }
    return ValueReaders.number(billNumberWords(text, money: units.contains("$"), quote: quote), allowedUnits: units)
  }

  /// A grouped value may need the label in its own quote, which the field reader does not receive.
  static func recoverBillNumbers(_ answer: inout BillAnswer, from omissions: [LeftOut]) -> [LeftOut] {
    let fields: [String: WritableKeyPath<BillAnswer, Quoted<Double>?>] = [
      "/kwh_billed": \.kwhBilled,
      "/prev_reading": \.previousReading,
      "/curr_reading": \.currentReading,
      "/total_amount": \.totalAmount,
      "/fixed_charges": \.fixedCharges,
    ]
    return omissions.filter { omission in
      guard let field = fields[omission.path], let words = omission.raw["value"]?.stringValue,
            let quote = omission.raw["quote"]?.stringValue, !quote.isEmpty,
            let number = billNumber(omission.path + "/value", words, quote: quote) else { return true }
      answer[keyPath: field] = Quoted(value: number, quote: quote)
      return false
    }
  }

  static func omittedFields(_ omissions: [LeftOut]) -> [String] {
    omissions.compactMap { omission in
      let field = omission.path.dropFirst()
      return field.contains("/") ? nil : String(field)
    }
  }

  /// True when the label shows this number anywhere. A comma may stand for the decimal point; watts may be in kW.
  static func labelShowsNumber(_ text: String, _ value: Double, watts: Bool) -> Bool {
    let numbers = text.matches(of: /[0-9]+(?:[.,][0-9]+)?/).compactMap { Double($0.output.replacingOccurrences(of: ",", with: ".")) }
    return numbers.contains { $0 == value || (watts && $0 * 1000 == value) }
  }

  static func nonblankLabelOmissions(_ omissions: [LeftOut]) -> [LeftOut] {
    func isBlank(_ value: JSONValue?) -> Bool {
      guard let value, value != .null else { return true }
      return value.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
    }

    // The model can express a missing rating as an empty fact instead of a JSON null.
    return omissions.filter { omission in
      if let fields = omission.raw.objectValue {
        return !isBlank(fields["value"]) || !isBlank(fields["quote"])
      }
      return !isBlank(omission.raw)
    }
  }

  static func omittedLabelQuotes(_ omissions: [LeftOut]) -> [String: String] {
    var quotes: [String: String] = [:]
    for omission in omissions {
      let field = omission.path.dropFirst()
      guard !field.contains("/"), omission.raw["value"] == .null,
            let quote = omission.raw["quote"]?.stringValue else { continue }
      quotes[String(field)] = quote
    }
    return quotes
  }

  static func decode<Value: Decodable>(_ type: Value.Type, json: JSONValue) -> Value? {
    try? JSONDecoder().decode(type, from: Data(json.serialized().utf8))
  }

  private static func billDate(_ text: String, source: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let spaced = trimmed.wholeMatch(of: #/([0-9]{1,2})\s+([0-9]{1,2}),?\s+([0-9]{4})/#)
    let written = spaced.map { "\($0.1)-\($0.2)-\($0.3)" } ?? trimmed
    if let direct = ValueReaders.date(written, sourceText: source) { return direct }

    // A named range with its year written once can establish the order of a numeric date.
    let year: Substring
    let first: Substring
    let second: Substring
    if let last = written.wholeMatch(of: #/([0-9]{1,2})([/.-])([0-9]{1,2})([/.-])([0-9]{4})/#), last.2 == last.4 {
      (year, first, second) = (last.5, last.1, last.3)
    } else if let start = written.wholeMatch(of: #/([0-9]{4})([/.-])([0-9]{1,2})([/.-])([0-9]{1,2})/#), start.2 == start.4 {
      (year, first, second) = (start.1, start.3, start.5)
    } else {
      return nil
    }
    let a = first.count == 1 ? "0\(first)" : String(first)
    let b = second.count == 1 ? "0\(second)" : String(second)
    let dates: Set = ["\(year)-\(a)-\(b)", "\(year)-\(b)-\(a)"]
    let matches = dates.filter { billRangeHasDate(source, $0) }
    return matches.count == 1 ? matches.first : nil
  }

}

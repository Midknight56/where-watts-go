import Foundation
import WhereWattsGoLogic

nonisolated struct WattsRules {
  struct Duty: Decodable {
    let thing: String?
    let dutyPercent: Double
    let source: String?
    let note: String?

    enum CodingKeys: String, CodingKey { case thing, dutyPercent = "duty_percent", source, note }
  }

  private struct DutyFile: Decodable {
    let rows: [Duty]
    let fallback: Duty

    enum CodingKeys: String, CodingKey { case rows, fallback = "default" }
  }
  private struct Currencies: Decodable { let listed: [String] }

  let shared: URL
  var domain: DomainData? { try? DomainData(shared: shared) }
  var meterPhoto: MeterPhotoRules? {
    read(MeterPhotoRules.self, at: shared.appending(path: "rules/meter-photo.json"))
  }

  var deviceReads: DeviceReadRules? {
    read(DeviceReadRules.self, at: shared.appending(path: "rules/device-reads.json"))
  }

  var writingWords: WritingWords? {
    read(WritingWords.self, at: shared.appending(path: "rules/writing-words.json"))
  }

  func typical(at url: URL? = nil) -> Typical? {
    try? Typical(contentsOf: url ?? shared.appending(path: "rules/typical.json"))
  }

  func duty(for name: String) -> Duty {
    let file = read(DutyFile.self, at: shared.appending(path: "rules/duty.json"))
    return file?.rows.first { $0.thing?.caseInsensitiveCompare(name) == .orderedSame }
      ?? file?.fallback ?? Duty(thing: nil, dutyPercent: 100, source: nil, note: nil)
  }

  var currencies: [String] {
    read(Currencies.self, at: shared.appending(path: "tables/currencies.json"))?.listed ?? Self.webCurrencies
  }

  /// The codes web's setup lists, used until a shared currencies table exists, so both pick from the same list.
  static let webCurrencies = ["USD", "CAD", "JMD", "GBP", "EUR", "AUD", "NZD", "MXN", "BSD", "BBD", "TTD", "INR"]

  var defaultCurrency: String {
    let local = Locale.current.currency?.identifier
    return local.flatMap { currencies.contains($0) ? $0 : nil } ?? "USD"
  }

  private func read<Value: Decodable>(_ type: Value.Type, at url: URL) -> Value? {
    guard let bytes = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(type, from: bytes)
  }
}

nonisolated enum WattsFormat {
  static let locale = Locale(identifier: "en_US")
  static func number(_ value: Double) -> String {
    value.formatted(FloatingPointFormatStyle<Double>(locale: locale).precision(.fractionLength(0...2)))
  }

  static func input(_ value: Double) -> String {
    value.formatted(FloatingPointFormatStyle<Double>(locale: locale).grouping(.never).precision(.fractionLength(0...12)))
  }

  static func parse(_ value: String) -> Double? {
    let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
    guard let number = Double(normalized), number.isFinite else { return nil }
    return number
  }

  static func amount(_ cents: Int, currency: String) -> String {
    let style = FloatingPointFormatStyle<Double>.Currency(code: currency, locale: locale).precision(.fractionLength(2))
    return (Double(cents) / 100).formatted(style)
  }
}

nonisolated enum WattsDeviceFields {
  static func load(shared: URL) -> [String] {
    let fallback = ["bill_picture", "bill_text", "account_number", "customer_name", "service_address",
                    "image", "picture", "photo_local_id"]
    let file = shared.appending(path: "tables/device_only.json")
    guard let data = try? Data(contentsOf: file),
          let fields = try? JSONDecoder().decode([String].self, from: data) else { return fallback }
    return fallback + fields
  }
}

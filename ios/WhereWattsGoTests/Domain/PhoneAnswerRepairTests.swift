import Foundation
import HybridKit
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct PhoneAnswerRepairTests {
  @Test(arguments: [
    ("null", "null", "null", "Lamp", [String]()),
    (#"{"value":null,"quote":""}"#, #"{"value":null,"quote":null}"#, #""""#, "lamp", []),
    (#"{"value":"","quote":" "}"#, #""""#, #"{"quote":""}"#, "Lamp rated", []),
    (#"{"value":120,"quote":"120 V"}"#, "null", "null", "a lamp", ["volts"]),
  ])
  func lampReadDistinguishesBlankFieldsFromRefusedValues(
    volts: String, amps: String, yearly: String, name: String, refused: [String]
  ) async throws {
    let label = "Lamp rated 7.5 W"
    let raw = """
    {"watts":{"value":"7.5 W","quote":"Lamp rated 7.5 W"},
     "volts":\(volts),"amps":\(amps),"kwh_per_year":\(yearly),"thing_name":"\(name)"}
    """
    let read = try #require(await replay(raw) { await $0.readWattsLabel(label) })
    var form = WattsThingInput()
    form.use(read.value.facts, side: read.side)
    #expect(form.watts == "7.5")
    #expect(form.volts.isEmpty && form.amps.isEmpty && form.yearly.isEmpty)
    #expect(read.side == .device)
    #expect(read.value.refused == refused)
  }

  @Test func recordedLabelsKeepQuotedFactsAndLeaveBlankFields() async throws {
    for row in try Self.sharedCases("label") {
      let args = try #require(row["args"])
      let expected = try #require(row["expected"])
      try await checkLabelRead(
        raw: #require(row["raw"]?.stringValue), source: #require(args["text"]?.stringValue),
        values: #require(expected["values"]), blank: names(expected["blank"])
      )
    }
    for row in try Self.recordings("f2_label") {
      let expected = try #require(row["value"]?.objectValue)
      let values = expected.compactMapValues { $0["value"] }
      try await checkLabelRead(
        raw: #require(row["raw"]).serialized(), source: "230V. Output 5V 2A (10W) Input 100-240V 50/60Hz 0.35A",
        values: .object(values), blank: omittedFields(row)
      )
    }
  }

  @Test func fencedLabelRecoversDecimalKilowattsAndLeavesEmptyFactsBlank() async throws {
    let raw = """
    ```json
    {"watts":{"quote":"1,2 kW","value":null},"volts":{"quote":"230V","value":230},"amps":{"quote":"","value":null},"kwh_per_year":{"quote":"","value":null}}
    ```
    """
    let source = "Power: 1,2 kW  230V"
    try await checkLabelRead(raw: raw, source: source, values: .object(["watts": .number(1200), "volts": .number(230)]),
                             blank: [])
    let cloud = await replay(raw, source: .inCloud) { await $0.readWattsLabel(source) }
    #expect(cloud == nil)
  }

  @Test func deviceLabelKeepsOnlyVoltsWhenOtherQuotesAreAbsent() async throws {
    let raw = #"{"amps":{"quote":"1.15 A","value":1.15},"kwh_per_year":{"quote":"263 kWh per year","value":263},"volts":{"quote":"230 V","value":230},"watts":{"quote":"1,200 W","value":1200}}"#
    let read = try #require(await replay(raw) { await $0.readWattsLabel("Power: 1,2 kW  230V") })
    #expect(read.value.facts.volts?.value == 230)
    #expect(read.value.facts.watts == nil)
    #expect(read.value.facts.amps == nil)
    #expect(read.value.facts.kwhPerYear == nil)
    #expect(Set(read.value.refused) == ["watts", "amps", "kwh_per_year"])
  }

  // iPad, 29 Nov: Apple's model added volts, amps and a yearly figure to "Lamp rated 7.5 W" on every read.
  @Test func madeUpLabelValuesStayBlankWithoutTheRedLine() async throws {
    let raw = #"{"watts":{"value":7.5,"quote":"7.5 W"},"volts":{"value":119,"quote":"119 V"},"amps":{"value":1.15,"quote":"1.15 A"},"kwh_per_year":{"value":263,"quote":"263 kWh per year"}}"#
    let read = try #require(await replay(raw) { await $0.readWattsLabel("Lamp rated 7.5 W") })
    #expect(read.value.facts.watts?.value == 7.5)
    #expect(Set(read.value.refused) == ["volts", "amps", "kwh_per_year"])
    #expect(Set(read.madeUp) == ["volts", "amps", "kwh_per_year"])
    #expect(WattsAddThing.shownRefusals(read).isEmpty)
  }

  @Test func aMisreadNumberOnTheLabelStillShowsTheRedLine() async throws {
    let raw = #"{"watts":{"value":2200,"quote":"2200W"},"volts":{"value":220,"quote":"2200W"},"amps":null,"kwh_per_year":null}"#
    let read = try #require(await replay(raw) { await $0.readWattsLabel("Model 2200W 220-240V") })
    #expect(read.value.refused == ["volts"])
    #expect(read.madeUp.isEmpty)
    #expect(WattsAddThing.shownRefusals(read) == ["volts"])
  }

  @Test func deviceLabelKeepsExactlyQuotedKilowattsAndVolts() async throws {
    let raw = #"{"amps":{"quote":"","value":null},"kwh_per_year":{"quote":"","value":null},"volts":{"quote":"230V","value":230},"watts":{"quote":"1,2 kW","value":1200}}"#
    try await checkLabelRead(raw: raw, source: "Power: 1,2 kW  230V",
                             values: .object(["watts": .number(1200), "volts": .number(230)]),
                             blank: [])
  }

  @Test func deviceLabelRecoversMissingValuesAcrossUnitSpacing() async throws {
    let raw = labelWithNullValues(watts: "1,2kW", volts: "230 V")
    try await checkLabelRead(raw: raw, source: "Power: 1,2 kW  230V",
                             values: .object(["watts": .number(1200), "volts": .number(230)]), blank: [])
  }

  @Test func labelRecoversThousandsFromWattsQuote() async throws {
    try await checkLabelRead(raw: labelWithNullValues(watts: "1,200 W"), source: "Rated 1,200 W",
                             values: .object(["watts": .number(1200)]), blank: [])
  }

  @Test func labelRecoversTwoDecimalDigitsFromKilowattsQuote() async throws {
    try await checkLabelRead(raw: labelWithNullValues(watts: "1,25 kW"), source: "Max 1,25 kW",
                             values: .object(["watts": .number(1250)]), blank: [])
  }

  @Test func labelRecoversEachFieldsOwnUnit() async throws {
    let raw = labelWithNullValues(watts: "1.5 kW", volts: "1234,567 V", amps: "1,25 A", yearly: "300 kWh")
    try await checkLabelRead(raw: raw, source: "1.5 kW / 1234,567 V / 1,25 A / 300 kWh",
                             values: .object(["watts": .number(1500), "volts": .number(1234567),
                                              "amps": .number(1.25), "kwh_per_year": .number(300)]), blank: [])
  }

  @Test(arguments: [
    ("0,001,200 W", "0,001,200 W"), ("1.200,5 W", "1.200,5 W"), ("1,200.5 W", "1,200.5 W"),
    ("20 watts", "20 watts"), ("20 V", "20 V"), ("20", "20"), ("25 W", "20 W"), ("20 W", "20 Wh"),
  ])
  func unclearWattsQuoteStaysBlankBesideRecoveredVolts(quote: String, power: String) async throws {
    try await checkLabelRead(raw: labelWithNullValues(watts: quote, volts: "230 V"), source: "Rated \(power) / 230 V",
                             values: .object(["volts": .number(230)]), blank: ["watts"])
  }

  @Test func wrongUnitsStayBlankBesideRecoveredWatts() async throws {
    let raw = labelWithNullValues(watts: "10 W", volts: "230 volts", amps: "2 ampere", yearly: "300 kWh/year")
    try await checkLabelRead(raw: raw, source: "10 W / 230 volts / 2 ampere / 300 kWh/year",
                             values: .object(["watts": .number(10)]), blank: ["volts", "amps", "kwh_per_year"])
  }

  @Test func recoveredLabelFactsStillHaveLimitsAndPowerCheck() async throws {
    let outside = labelWithNullValues(watts: "100 kW", volts: "230 V", amps: "0 A", yearly: "-2 kWh")
    try await checkLabelRead(raw: outside, source: "100 kW / 230 V / 0 A / -2 kWh",
                             values: .object(["volts": .number(230)]), blank: ["watts", "amps", "kwh_per_year"])

    let mismatch = labelWithNullValues(watts: "1000 W", volts: "230 V", amps: "1 A")
    let read = await replay(mismatch) { await $0.readWattsLabel("1000 W / 230 V / 1 A") }
    #expect(read?.value.flag == "check the label")
  }

  private func labelWithNullValues(watts: String? = nil, volts: String? = nil, amps: String? = nil,
                                   yearly: String? = nil) -> String {
    func fact(_ quote: String?) -> JSONValue {
      quote.map { .object(["quote": .string($0), "value": .null]) } ?? .null
    }
    return JSONValue.object(["watts": fact(watts), "volts": fact(volts), "amps": fact(amps),
                             "kwh_per_year": fact(yearly)]).serialized()
  }

  @Test func recordedHoursKeepNumbersAndAskForDroppedEntries() async throws {
    for row in try Self.sharedCases("hours") {
      let args = try #require(row["args"])
      let expected = try #require(row["expected"])
      try await checkHoursRead(
        raw: #require(row["raw"]?.stringValue), line: #require(args["line"]?.stringValue),
        things: names(args["names"]), values: #require(expected["values"]), blank: names(expected["blank"])
      )
    }
    for row in try Self.recordings("f3_hours") {
      let expected = try #require(row["value"]?["items"]?.arrayValue)
      var values: [String: JSONValue] = ["Fridge": .number(24)]
      for item in expected {
        values[try #require(item["thing_name"]?.stringValue)] = try #require(item["hours_per_day"])
      }
      try await checkHoursRead(raw: #require(row["raw"]).serialized(), line: "fridge all day, tv like 3 hrs, ac 6",
                               things: ["Fridge", "TV", "A/C"], values: .object(values), blank: [])
    }
  }

  @Test func clockWindowStaysBlankAndDroppedEntriesAreNamedOrNumbered() async throws {
    let raw = #"{"items":[{"thing_name":"Fan","hours_per_day":"10PM-6AM"},{"thing_name":"Lamp","hours_per_day":"2 h/day"},{"hours_per_day":4},{"thing_name":"Heater","hours_per_day":"unknown"}],"extra":true}"#
    let read = await replay(raw) {
      await $0.readWattsHours("Fan 10PM-6AM, Lamp 2 h/day", things: ["Fan", "Lamp"].map { WattsThing(name: $0) })
    }
    #expect(read?.value.match.matched == [HoursItem(thingName: "Lamp", hoursPerDay: 2)])
    #expect(read?.value.unread == ["Fan", "#3", "Heater"])
  }

  @Test func recordedBillsKeepCheckedFieldsAndAskForMissingValues() async throws {
    for row in try Self.sharedCases("bill", "billphoto") {
      let raw = try #require(row["raw"]?.stringValue)
      let expected = try #require(row["expected"])
      let source: String
      if let text = row["args"]?["text"]?.stringValue {
        source = text
      } else {
        // iPhone reads pasted bills. Use the recorded quote text to replay the photo answer in that path.
        let body = raw.split(separator: "\n").dropFirst().dropLast().joined(separator: "\n")
        let fields = try #require(JSONValue(json: body).objectValue)
        source = fields.keys.sorted().compactMap { fields[$0]?["quote"]?.stringValue }.joined(separator: "\n")
      }
      try await checkBillRead(raw: raw, source: source, values: #require(expected["values"]), blank: names(expected["blank"]))
    }
    for row in try Self.recordings("f4_bill") {
      try await checkBillRead(
        raw: #require(row["raw"]).serialized(), source: "Energy 412 kWh. Pay $68.40 by Nov 20, 2026.",
        values: .object([:]), blank: omittedFields(row)
      )
    }
  }

  @Test func repairUsesBillSourceAndKeepsOptionalFieldsBlank() async throws {
    let raw = #"{"period_start":{"value":"10/01/2026","quote":"Oct 1"},"period_end":{"value":"Oct 31, 2026","quote":"Oct 31"},"kwh_billed":{"value":"412 kWh","quote":"412 kWh"},"total_amount":{"value":"$68.40","quote":"$68.40"},"fixed_charges":{"value":"12 kWh","quote":"12 kWh"},"reading_kind":null,"prev_reading":null,"curr_reading":null,"extra":"ignored"}"#
    let source = "Oct 1 to Oct 31, 2026\n412 kWh\n$68.40\n12 kWh"
    let expected: JSONValue = .object([
      "period_start": .string("2026-10-01"), "period_end": .string("2026-10-31"),
      "kwh_billed": .number(412), "total_amount": .number(6840),
    ])
    try await checkBillRead(raw: raw, source: source, values: expected, blank: ["fixed_charges"])
  }

  @Test func repairDoesNotConvertUnitsOrSkipQuoteChecks() async throws {
    let raw = #"{"watts":{"value":"1.2 kW","quote":"1.2 kW"},"volts":{"value":"230 volts","quote":"invented 230 V"},"amps":{"value":"0.35 ampere","quote":"0.35 A"},"kwh_per_year":null,"extra":true}"#
    try await checkLabelRead(raw: raw, source: "Power 1.2 kW, 230 V, 0.35 A",
                             values: .object(["amps": .number(0.35)]), blank: ["watts", "volts"])
  }

  @Test func ambiguousBillDatesRequireOneReadingInTheSource() async {
    let raw = #"{"period_start":{"value":"10/01/2026","quote":"From 10/01/2026"},"period_end":null,"kwh_billed":null,"total_amount":null,"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    let source = "From 10/01/2026"
    let alone = await replay(raw) { await $0.readWattsBill(source) }
    let supported = await replay(raw) { await $0.readWattsBill(source + " (October 1, 2026)") }
    let ambiguous = await replay(raw) { await $0.readWattsBill(source + " (October 1, 2026 or January 10, 2026)") }
    #expect(alone?.value.refused == ["period_start"])
    #expect(supported?.value.partial?.periodStart == "2026-10-01")
    #expect(ambiguous?.value.refused == ["period_start"])
  }

  @Test func onlyRepairReadsAcceptDeviceShapeChanges() async {
    let raw = #"{"watts":{"value":"10 W","quote":"10 W"},"volts":null,"amps":null,"kwh_per_year":null,"extra":true}"#
    let device = await replay(raw) { await $0.readWattsLabel("10 W") }
    let cloud = await replay(raw, source: .inCloud) { await $0.readWattsLabel("10 W") }
    let missingItems = await replay(#"{"extra":[]}"#) { await $0.readWattsHours("Fan 4", things: [WattsThing(name: "Fan")]) }
    #expect(device?.value.facts.watts?.value == 10)
    #expect(cloud == nil)
    #expect(missingItems == nil)
    let optedIn = WattsFeature.allCases.filter { AppModel.wattsSpec($0).deviceSalvage }
    #expect(optedIn == [.label, .hours, .bill])
  }

  private func replay<T>(_ raw: String, source: AnswerSource = .onDevice, _ read: (AppModel) async -> T) async -> T {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    return await read(fixture.makeApp(steps: [.answer(raw, source: source)], online: false))
  }

  private static func sharedCases(_ reads: String...) throws -> [JSONValue] {
    let url = Rig.sharedURL.appending(path: "fixtures/device-answer-sweep.json")
    let rows = try #require(JSONValue(data: Data(contentsOf: url))["cases"]?.arrayValue)
    return rows.filter { $0["read"]?.stringValue.map(reads.contains) == true }
  }

  private static func recordings(_ feature: String) throws -> [JSONValue] {
    let url = try #require(Bundle(for: WorkspaceFixtureBundle.self).url(forResource: "phone-answers", withExtension: "json"))
    let rows = try #require(JSONValue(data: Data(contentsOf: url)).arrayValue)
    let matches = rows.filter { $0["schema"]?.stringValue == "where-watts-go/ai/\(feature).schema.json" }
    #expect(matches.count == (feature == "f2_label" ? 2 : 1))
    return matches
  }

  private func names(_ array: JSONValue?) -> [String] {
    array?.arrayValue?.compactMap(\.stringValue) ?? []
  }

  private func omittedFields(_ row: JSONValue) -> [String] {
    row["leftOut"]?.arrayValue?.compactMap { $0["path"]?.stringValue.map { String($0.dropFirst()) } } ?? []
  }

  private func checkLabelRead(raw: String, source: String, values: JSONValue, blank: [String]) async throws {
    let read = await replay(raw) { await $0.readWattsLabel(source) }
    #expect(read != nil, Comment(rawValue: source))
    guard let read else { return }
    let facts = read.value.facts
    var form = WattsThingInput()
    form.use(facts, side: read.side)
    let fields = ["watts": form.watts, "volts": form.volts, "amps": form.amps, "kwh_per_year": form.yearly]
    #expect(fields.compactMapValues { Double($0).map(JSONValue.number) } == values.objectValue, Comment(rawValue: source))
    #expect(Set(read.value.refused) == Set(blank), Comment(rawValue: source))
    #expect(blank.allSatisfy { fields[$0] == "" }, Comment(rawValue: source))
  }

  private func checkHoursRead(raw: String, line: String, things: [String], values: JSONValue, blank: [String]) async throws {
    let read = await replay(raw) { app in await app.readWattsHours(line, things: things.map { WattsThing(name: $0) }) }
    #expect(read != nil, Comment(rawValue: line))
    guard let read else { return }
    let items = read.value.match.matched + read.value.match.pick
    let actual = Dictionary(items.map { ($0.thingName, JSONValue.number($0.hoursPerDay)) }, uniquingKeysWith: { first, _ in first })
    #expect(actual == values.objectValue, Comment(rawValue: line))
    #expect(Set(blank).isSubset(of: Set(read.value.unread)), Comment(rawValue: line))
    #expect(Set(actual.keys).isDisjoint(with: read.value.unread), Comment(rawValue: line))
  }

  private func checkBillRead(raw: String, source: String, values: JSONValue, blank: [String]) async throws {
    let read = await replay(raw) { await $0.readWattsBill(source) }
    #expect(read != nil, Comment(rawValue: source))
    guard let read else { return }
    let fields = try #require(read.value.bill.map(PartialBill.init) ?? read.value.partial)
    let draft = WattsBillDraft(fields, quotes: fields.quotes)
    let actual = [
      "period_start": fields.periodStart.map(JSONValue.string),
      "period_end": fields.periodEnd.map(JSONValue.string),
      "kwh_billed": fields.kwhBilled.map(JSONValue.number),
      "total_amount": fields.totalAmount.map { .number(Double($0)) },
      "fixed_charges": fields.fixedCharges.map { .number(Double($0)) },
      "prev_reading": fields.previousReading.map(JSONValue.number),
      "curr_reading": fields.currentReading.map(JSONValue.number),
      "reading_kind": fields.quotes["reading_kind"].map { _ in .string(draft.kind.rawValue) },
    ].compactMapValues { $0 }
    #expect(actual == values.objectValue, Comment(rawValue: source))
    #expect(Set(read.value.refused) == Set(blank), Comment(rawValue: source))
    #expect(blank.allSatisfy { fields.quotes[$0] == nil }, Comment(rawValue: source))
  }
}

private final class WorkspaceFixtureBundle {}

import Foundation
import HybridKit
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

private struct PhoneBankRow<Input: Decodable, Expected: Decodable>: Decodable {
  let id: String
  let input: Input
  let raw: [String]
  let expect: Expected
}

@MainActor
struct PhoneBankTests {
  private struct HoursInput: Decodable {
    let line: String
    let names: [String]
  }

  private struct HoursExpected: Decodable {
    let matched: [HoursItem]
    let pick: [HoursItem]
    let refused: [HoursItem]
    let unread: [String]
  }

  private struct BillInput: Decodable {
    let text: String
  }

  private func row<Input, Expected>(_ file: String, _ id: String, _: PhoneBankRow<Input, Expected>.Type) throws
    -> PhoneBankRow<Input, Expected> {
    let url = Rig.sharedURL.appending(path: "fixtures/phone-bank/\(file).json")
    let rows = try JSONDecoder().decode([PhoneBankRow<Input, Expected>].self, from: Data(contentsOf: url))
    return try #require(rows.first { $0.id == id })
  }

  @Test(arguments: ["wwg-hours-06", "wwg-hours-b05", "wwg-hours-c03", "wwg-hours-c04", "wwg-hours-c05",
                    "wwg-hours-c06", "wwg-hours-c07", "wwg-hours-c08", "wwg-hours-c10"])
  func replaysHours(_ id: String) async throws {
    let sample = try row("hours", id, PhoneBankRow<HoursInput, HoursExpected>.self)
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: sample.raw.map { .answer($0, source: .onDevice) }, online: false)
    let things = sample.input.names.map { WattsThing(name: $0) }
    let read = try #require(await app.readWattsHours(sample.input.line, things: things)?.value)
    #expect(read.match == HoursMatch(matched: sample.expect.matched, pick: sample.expect.pick, refused: sample.expect.refused))
    #expect(read.unread == sample.expect.unread)
  }

  @Test(arguments: ["wwg-bill-02", "wwg-bill-b01", "wwg-bill-b07", "wwg-bill-b09"])
  func replaysBillNumberForms(_ id: String) async throws {
    let sample = try row("bill", id, PhoneBankRow<BillInput, BillCheck>.self)
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: sample.raw.map { .answer($0, source: .onDevice) }, online: false)
    let read = await app.readWattsBill(sample.input.text)?.value
    #expect(read == sample.expect)
  }

  @Test func minutesUseTheSourceForThatThing() async throws {
    let raw = #"{"items":[{"thing_name":"Fan","hours_per_day":"45 mins"},{"thing_name":"Light","hours_per_day":"45 mins"}]}"#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let read = try #require(await app.readWattsHours("fan 45 mins, light 0.75 hours",
                                                   things: ["Fan", "Light"].map { WattsThing(name: $0) })?.value)
    #expect(read.match.matched == [HoursItem(thingName: "Fan", hoursPerDay: 0.75)])
    #expect(read.unread == ["Light"])
  }

  @Test func aSpaceGroupedBillValueUsesItsOwnQuote() async throws {
    let raw = #"{"period_start":null,"period_end":null,"kwh_billed":{"value":"1 015","quote":"TOTAL kWh: 1 015"},"total_amount":{"value":"1 015","quote":"1 015 kWh"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let read = try #require(await app.readWattsBill("TOTAL kWh: 1 015\n1 015 kWh")?.value)
    #expect(read.partial?.kwhBilled == 1015)
    #expect(read.partial?.totalAmount == nil)
    #expect(read.refused == ["total_amount"])
  }
}

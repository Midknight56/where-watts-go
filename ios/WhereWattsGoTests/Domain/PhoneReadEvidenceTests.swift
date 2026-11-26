import HybridKit
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct PhoneReadEvidenceTests {
  @Test func deviceUseCountLeavesHoursBlank() async throws {
    let raw = #"{"items":[{"thing_name":"Kettle","hours_per_day":3},{"thing_name":"Fan","hours_per_day":2}]}"#
    let read = try await readHours(raw, line: "Kettle 3x a day and Fan 2 hours", names: ["Kettle", "Fan"])
    #expect(read.match.matched == [HoursItem(thingName: "Fan", hoursPerDay: 2)])
    #expect(read.unread == ["Kettle"])
  }

  @Test func deviceZeroHoursNeedEvidenceForEachThing() async throws {
    let raw = #"{"items":[{"thing_name":"TV","hours_per_day":0},{"thing_name":"AC","hours_per_day":0}]}"#
    let read = try await readHours(raw, line: "TV 0.5h, AC 0h", names: ["TV", "AC"])
    #expect(read.match.matched == [HoursItem(thingName: "AC", hoursPerDay: 0)])
    #expect(read.unread == ["TV"])
  }

  @Test func devicePaymentDateLeavesBillPeriodEndBlank() async throws {
    let raw = #"{"period_start":{"value":"2026-10-01","quote":"Service from 2026-10-01"},"period_end":{"value":"2026-10-21","quote":"AUTOPAY: 2026-10-21"},"kwh_billed":null,"total_amount":null,"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let checked = try #require(await app.readWattsBill("Service from 2026-10-01\nAUTOPAY: 2026-10-21")).value
    #expect(checked.partial?.periodStart == "2026-10-01")
    #expect(checked.partial?.periodEnd == nil)
    #expect(checked.refused == ["period_end"])
  }

  private func readHours(_ raw: String, line: String, names: [String]) async throws -> WattsHoursRead {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    return try #require(await app.readWattsHours(line, things: names.map { WattsThing(name: $0) })).value
  }
}

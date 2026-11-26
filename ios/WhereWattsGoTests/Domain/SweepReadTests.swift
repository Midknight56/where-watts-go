import Foundation
import HybridKit
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct SweepReadTests {
  @Test(arguments: [false, true])
  func duplicateHoursAskOnlyForConflicts(_ conflicts: Bool) async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let fan = WattsThing(name: "Fan")
    let tv = WattsThing(name: "TV")
    let last = conflicts ? 8 : 3
    let raw = #"{"items":[{"thing_name":"tv","hours_per_day":3},{"thing_name":"Fan","hours_per_day":2},{"thing_name":"TV","hours_per_day":\#(last)}]}"#
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let result = try #require(await app.readWattsHours("TV 3 hours and Fan 2 hours", things: [tv, fan])).value
    #expect(result.match.matched.map(\.thingName) == (conflicts ? ["Fan"] : ["TV", "Fan"]))
    #expect(result.match.pick.isEmpty)
    #expect(result.unread == (conflicts ? ["TV"] : []))
  }

  @Test func aConflictStaysBlankEvenWhenTheLineSaysAllDay() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let raw = #"{"items":[{"thing_name":"TV","hours_per_day":3},{"thing_name":"TV","hours_per_day":8}]}"#
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let result = try #require(await app.readWattsHours("TV all day", things: [WattsThing(name: "TV")])).value
    #expect(result.match.matched.isEmpty)
    #expect(result.unread == ["TV"])
  }

  @Test func phoneCutsUseTheFirstNameEvenWhenItsRowComesLater() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let raw = #"{"cuts":[{"thing_name":"Fridge","text":"Save 42."},{"thing_name":"A/C","text":"Start with the A/C."}]}"#
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let answer = try await app.wordWattsCuts(["A/C", "Fridge"]).get()
    #expect(answer.value.text == "Start with the A/C.")
    #expect(answer.side == .device)
  }

  @Test(arguments: [
    ("PlayStation 5", "Start with the PlayStation 5.", true),
    ("PlayStation 5", "Start with the PlayStation 5. Save 10.", false),
    ("AC 12000 BTU", "Start with the AC.", false)
  ])
  func onlyNumbersInTheExactCutNameAreAllowed(_ name: String, _ text: String, _ accepted: Bool) async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let raw = try #require(WattsJSON.text(["cuts": [["thing_name": name, "text": text]]]))
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let answer = try? await app.wordWattsCuts([name]).get()
    #expect((answer != nil) == accepted)
  }

  @Test func theMeterDevicePromptCopiesTheUnitAndSerialSeparately() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let prompt = try #require(app.wattsPrompt(.meter, vars: [:], onDevice: true))
    #expect(prompt.contains("up to 7 digits before the decimal"))
    #expect(prompt.contains("printed unit"))
    #expect(prompt.contains("printed serial"))
    let example = try #require(app.deviceExample(.meter))
    let json = try JSONValue(data: Data(example.example.utf8))
    let schema = try #require(app.guards["f5_meter_device.schema.json"])
    #expect(schema.validate(json).isEmpty)
  }

  @Test func waitingOfflineRatesUseTheSharedConnectionLine() {
    #expect(S.t("rates_queued") == "Waiting for a connection.")
  }
}

@MainActor
struct MissingReadModelTests {
  private func enableCloud(_ app: AppModel) {
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "US")
    app.setCloudHelp(true)
  }

  @Test(arguments: [WattsFeature.label, .hours, .meter, .bill])
  func missingModelWithCloudAvailable(_ feature: WattsFeature) {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(backend: FakeBackend([], availability: .appleIntelligenceNotEnabled))
    enableCloud(app)
    let notice = app.wattsReadNotice(feature, text: "Fan 4 hours")
    // A bill has no cloud route, even with cloud help enabled.
    #expect(notice == (feature == .bill ? "gate.not_ready" : nil))
  }

  @Test(arguments: [WattsFeature.label, .hours, .meter, .bill])
  func missingModelWithoutCloud(_ feature: WattsFeature) {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(online: false, backend: FakeBackend([], availability: .appleIntelligenceNotEnabled))
    enableCloud(app)
    #expect(app.wattsReadNotice(feature, text: "Fan 4 hours") == "gate.not_ready")
  }

  @Test(arguments: [WattsFeature.label, .hours])
  func privateInputNeedsTheMissingModelNotice(_ feature: WattsFeature) {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(backend: FakeBackend([], availability: .appleIntelligenceNotEnabled))
    enableCloud(app)
    #expect(app.wattsReadNotice(feature, text: "Account number 1234567890") == "gate.not_ready")
  }
}

@MainActor
struct BillSweepTests {
  @Test func aReadRangeCanBeSavedAfterConfirming() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let raw = #"{"period_start":{"value":"2026-10-01","quote":"Oct 1"},"period_end":{"value":"2026-10-31","quote":"Oct 31"},"kwh_billed":{"value":412,"quote":"Energy used 412 kWh"},"total_amount":{"value":68.4,"quote":"Amount due $68.40"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    let source = "Oct 1 to Oct 31, 2026\nEnergy used 412 kWh\nAmount due $68.40"
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let result = try #require(await app.readWattsBill(source))
    let bill = try #require(result.value.bill)
    let draft = WattsBillDraft(PartialBill(bill), quotes: bill.quotes)
    let checked = try #require(draft.checked(source: source)?.bill)
    #expect(checked.use.periodStart == "2026-10-01")
    #expect(checked.quotes["period_start"] == "Oct 1")
    try #require(app.startTestWorkspace(name: "Studio"))
    #expect(app.wattsBills.isEmpty)
    #expect(app.saveWattsBill(id: Dates.newId(), bill: checked, details: WattsBillPrivate(billText: source)))
    #expect(app.wattsBills.count == 1)
  }

  @Test func typedBillCompletesOnlyTheRefusedFields() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let raw = #"{"period_start":{"value":"2026-10-01","quote":"Oct 1"},"period_end":{"value":"2026-10-31","quote":"Oct 31"},"kwh_billed":{"value":412,"quote":"Energy used 412 kWh"},"total_amount":{"value":88.4,"quote":"Amount due $68.40"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    let source = "Oct 1 to Oct 31, 2026\nEnergy used 412 kWh\nAmount due $68.40"
    let app = fixture.makeApp(steps: [.answer(raw, source: .onDevice)], online: false)
    let result = try #require(await app.readWattsBill(source))
    let partial = try #require(result.value.partial)
    var draft = WattsBillDraft(partial, quotes: partial.quotes)
    #expect(draft.start == "2026-10-01")
    #expect(draft.energy == "412")
    #expect(draft.total.isEmpty)
    draft.total = "68.40"
    let bill = try #require(draft.checked(source: source)?.bill)
    #expect(bill.use.totalAmount == 6840)
    #expect(bill.quotes["period_end"] == "Oct 31")
  }
}

import Foundation
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct ModelWritingTests {
  private static let names = ["A/C", "Fridge", "Light bulb"]
  nonisolated private static let recordedLines = [
    "Cut {{SAVE_MONEY}} for A/C, save {{SAVE_KWH}} KWH, estimate {{HOURS}} hours, now {{HOURS_NOW}} hours.",
    "A/C - {{SAVE_MONEY}} - {{SAVE_KWH}} - {{HOURS}} hours - {{HOURS_NOW}} hours",
    "Cut {{SAVE_MONEY}} for A/C, {{SAVE_KWH}} kWh, {{HOURS}} hours, {{HOURS_NOW}} hours.",
    "Cut {{SAVE_MONEY}} for energy savings, using {{SAVE_KWH}} KWH and {{HOURS}} hours, now at {{HOURS_NOW}}",
    "Cut the A/C to {{SAVE_MONEY}} and {{SAVE_KWH}}, saving {{HOURS}} of energy, now {{HOURS_NOW}}",
    "Cut {{SAVE_MONEY}} for {{SAVE_KWH}} and {{HOURS}} hours, adjusting from {{HOURS_NOW}}",
    "Cut A/C to save {{SAVE_MONEY}} and {{SAVE_KWH}} over {{HOURS}} hours, compared to {{HOURS_NOW}}.",
    "Cut {{HOURS}} hours to {{SAVE_KWH}}, saving {{SAVE_MONEY}}.",
    "Light bulb changes save {{SAVE_MONEY}} & {{SAVE_KWH}}, implementing {{HOURS}} hours of brightness changes, now {{HOURS_NOW}}",
    "Start with the A/C and turn off the Fridge.",
    "Start with the Fridge.",
  ]
  nonisolated private static let refusedBodies = [
    "Dear [Power Provider Name],\n\nI am writing to politely request a review of my recent bill, dated {{BILL_DATE}}.  The bill appears to be based on an estimated reading.\n\nPlease check the account {{ACCOUNT}} and verify the accuracy of the billing.\n\nThank you for your time and assistance.\n\nSincerely,\n{{NAME}}\n\n readings: {{READINGS_TABLE}}",
    "Dear {{POWER_PROVIDER}},",
    "the readings taken on {{READINGS_TABLE}} are attached",
    "Could you please check the estimated reading for Example Power?",
    "Could you please check the estimated reading with Bill?",
    "Could you please check the estimated reading on bill two?",
    "Could you please check the estimated reading? Could you please check the bill?",
    "Could you please check the bill?",
    "Could you please **check** the estimated reading?",
    "Could you please check the readings?",
    "Could you please check the  estimated reading?",
    "Could you please check the estimated reading",
    "Could you please check the estimated reading on the bill on the bill on the bill on the bill on the bill on the bill on the bill?",
  ]

  private func cloudReply(_ raw: String, fixture: WorkspaceFixture) -> AppModel {
    let app = fixture.makeApp(steps: [.answer(raw, source: .inCloud)])
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "US")
    app.setCloudHelp(true)
    return app
  }

  private func withSend<Value: Sendable>(_ app: AppModel, _ read: @escaping @MainActor () async -> Value) async -> Value {
    let task = Task { await read() }
    for _ in 0..<100 {
      if let request = WattsAsk.shared.request {
        let logged = app.recordSend(request)
        #expect(logged)
        WattsAsk.shared.finish(logged)
        return await task.value
      }
      try? await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Expected the Send sheet")
    WattsAsk.shared.finish(false)
    return await task.value
  }

  private func cutReply(_ name: String, _ line: String) throws -> String {
    try #require(WattsJSON.text(["cuts": [["thing_name": name, "text": line]]]))
  }

  private func noteReply(_ subject: String, _ body: String) throws -> String {
    try #require(WattsJSON.text(["subject": subject, "body": body]))
  }

  @Test(arguments: recordedLines)
  func refusesRecordedCutLines(_ line: String) async throws {
    let name = line.hasPrefix("Light bulb") ? "Light bulb" : "A/C"
    let raw = try cutReply(name, line)
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect((try? await withSend(app) { await app.wordWattsCuts(Self.names) }.get()) == nil)
  }

  @Test(arguments: ["**Fridge**", "Fan Two", "Desk Fan", "A/C\n", "A B C D E F G H I J"])
  func refusesCutNamesOutsideTheRule(_ name: String) async throws {
    let line = name == "**Fridge**" ? "**Start with the Fridge.**" : "Start with the \(name)."
    let raw = try cutReply(name, line)
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    let second = name == "Desk Fan" ? "Fan" : "Light bulb"
    #expect((try? await withSend(app) { await app.wordWattsCuts([name, second]) }.get()) == nil)
  }

  @Test(arguments: [0, 2])
  func refusesCutsWithoutExactlyOneEntry(_ count: Int) async throws {
    let cut = ["thing_name": "A/C", "text": "Start with the A/C."]
    let raw = try #require(WattsJSON.text(["cuts": Array(repeating: cut, count: count)]))
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect((try? await withSend(app) { await app.wordWattsCuts(Self.names) }.get()) == nil)
  }

  @Test(arguments: ["A/C", "Réfrigérateur", "Fan 2", "A B C D E F G H I"])
  func acceptsTheCheckedCutSentence(_ name: String) async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let raw = try cutReply(name, "Start with the \(name).")
    let app = cloudReply(raw, fixture: fixture)
    #expect((try? await withSend(app) { await app.wordWattsCuts([name, "Light bulb"]) }.get())?.side == .cloud)
  }

  @Test(arguments: refusedBodies)
  func refusesProviderWording(_ body: String) async throws {
    let raw = try noteReply("Please check", body)
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect(await withSend(app) { await app.wordWattsNote(.estimated) } == nil)
  }

  @Test(arguments: ["Refund 123", "Bill check"])
  func acceptsCheckedReadingsRequestWithAnySubject(_ subject: String) async throws {
    let request = "Could you please check why my meter readings do not match the bill?"
    let raw = try noteReply(subject, request)
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    let answer = try #require(await withSend(app) { await app.wordWattsNote(.readingsDiffer) })
    #expect(answer.side == .cloud)
    let strings = try #require(app.wattsRules.domain?.strings)
    let note = WattsWording.note(answer.value, kind: .readingsDiffer, values: [
      "NAME": "Alex", "ACCOUNT": "A-74", "BILL_DATE": "Oct 31, 2026", "READINGS_TABLE": "Oct 31 1000",
    ], strings: strings)
    #expect(note.subject == "Please check my power bill")
    #expect(note.body == "Hello,\n\n\(request)\n\nMy account is A-74. My bill is dated Oct 31, 2026. Here are my meter readings:\n\nOct 31 1000\n\nThank you,\nAlex")
  }

  @Test func acceptsCheckedEstimatedRequest() async throws {
    let raw = try noteReply("Bill check", "Could you please check the estimated reading on my bill?")
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect(await withSend(app) { await app.wordWattsNote(.estimated) }?.side == .cloud)
  }

  @Test func writesOnDeviceWhenOffline() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let cuts = #"{"cuts":[{"thing_name":"A/C","text":"Start with the A/C."}]}"#
    let note = #"{"subject":"Bill check","body":"Could you please check the estimated reading on my bill?"}"#
    let app = fixture.makeApp(steps: [.answer(cuts, source: .onDevice), .answer(note, source: .onDevice)], online: false)
    let cutSide = (try? await app.wordWattsCuts(Self.names).get())?.side
    let noteSide = await app.wordWattsNote(.estimated)?.side
    #expect([cutSide, noteSide] == [.device, .device])
  }

  @Test func sendsOnlyThingNamesForCuts() throws {
    let data = try JSONEncoder().encode(cloudCutsBody(thingNames: Self.names))
    let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: [String]])
    #expect(fields == ["thing_names": Self.names])
  }

  @Test(arguments: RecordedWritingReplies.cuts)
  func refusesRecordedChromeCutAnswers(_ raw: String) async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect((try? await withSend(app) { await app.wordWattsCuts(["A/C", "Fridge", "Fan", "TV", "Light"]) }.get()) == nil)
  }

  @Test(arguments: RecordedWritingReplies.notes)
  func refusesRecordedChromeWholeNotes(_ raw: String) async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect(await withSend(app) { await app.wordWattsNote(.estimated) } == nil)
  }

  @Test(arguments: RecordedWritingReplies.readingsDiffer)
  func refusesRecordedChromeReadingsRequests(_ raw: String) async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = cloudReply(raw, fixture: fixture)
    #expect(await withSend(app) { await app.wordWattsNote(.readingsDiffer) } == nil)
  }
}

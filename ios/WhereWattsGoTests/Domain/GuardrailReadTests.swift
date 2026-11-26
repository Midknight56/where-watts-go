import Foundation
import HybridKit
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

@MainActor
struct GuardrailReadTests {
  private static let refusal = HybridError(.guardrail, "May contain unsafe content")

  @Test func refusedCutsShowTheRuleLineAndItsAppSource() async throws {
    let rig = Rig(steps: [.error(Self.refusal)], online: false)
    defer { rig.fixture.cleanUp() }
    let app = rig.app
    let thing = WattsThing(name: "A/C", watts: 900, hoursPerDay: 8, dutyPercent: 75)
    let bill = BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: 400, totalAmount: 15000)
    try #require(app.saveWattsThing(thing))
    try #require(app.saveWattsBill(id: "cuts-bill", bill: BillFields(use: bill), details: WattsBillPrivate()))

    let read = await WattsCuts.write(app, names: app.wattsThings.map(\.name))
    let backend = try #require(app.ai.backend as? FakeBackend)
    #expect(backend.requests.map(\.route.startsOnDevice) == [true])
    #expect(await app.ai.ledger.store.entries().last?.failure == .guardrail)
    #expect(read.model == nil)

    let strings = try #require(app.wattsRules.domain?.strings)
    let rate = try #require(allInRate(bill))
    let saved = try #require(savings(thing.use, change: .oneHourLess, days: 30, rate: rate))
    let line = try #require(WattsWording.cut(thing: thing, saving: saved, currency: "USD", strings: strings).text)
    #expect(line == "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.")
    #expect(read.ruleSource == "By the app")
    let shown = [line, read.ruleSource ?? "", read.model?.value.text ?? ""].joined(separator: " ").lowercased()
    for word in ["error", "failed", "unsafe", "model missing", "apple intelligence"] {
      #expect(!shown.contains(word))
    }
  }

  @Test(arguments: [WattsFeature.label, .hours, .bill, .note])
  func deviceReadRefusalKeepsTheModelReady(_ feature: WattsFeature) async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.error(Self.refusal)], online: false)
    let text = "Fan 4 hours"
    switch feature {
    case .label: #expect(await app.readWattsLabel(text) == nil)
    case .hours: #expect(await app.readWattsHours(text, things: [WattsThing(name: "Fan")]) == nil)
    case .bill: #expect(await app.readWattsBill(text) == nil)
    case .note:
      var timedOut = false
      #expect(await app.wordWattsNote(.estimated, onDeviceTimeout: { timedOut = true }) == nil)
      #expect(!timedOut)
    default: Issue.record("Expected a device read")
    }
    #expect(await app.ai.ledger.store.entries().last?.failure == .guardrail)
    #expect(app.gateState == .ready)
    #expect(app.wattsReadNotice(feature, text: text) == nil)
  }

  @Test func probeRefusalKeepsTheModelReady() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.error(Self.refusal)])
    guard case let .failure(error) = await app.ai.tryDevice() else {
      Issue.record("Expected a refusal")
      return
    }
    #expect(error.kind == .guardrail)
    #expect(app.gateState == .ready)
    #expect(!ModelGate.canOpenSettings(app.gateState))
  }

  @Test(arguments: [WattsFeature.labelPhoto, .meter, .rates])
  func cloudOnlyReadRefusalKeepsTheModelReady(_ feature: WattsFeature) async {
    let rig = Rig(steps: [.error(Self.refusal)])
    defer { rig.fixture.cleanUp() }
    let app = rig.app
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: "US")
    app.setCloudHelp(true)
    let files = feature == .rates ? [] : [FilePart(mimeType: "image/jpeg", data: Data([0xff, 0xd8, 0xff, 0xd9]))]
    let result = await app.wattsAnswer(AppModel.wattsSpec(feature), WattsLabelPhotoAnswer.self, files: files, approved: true)
    guard case let .failure(error) = result else {
      Issue.record("Expected a refusal")
      return
    }
    #expect(error.kind == .guardrail)
    #expect(app.gateState == .ready)
    #expect(app.wattsReadNotice(feature) == nil)
  }

  @Test func missingDeviceDoesNotGetTheRefusalSource() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.fail(.deviceMissing)], online: false)
    let read = await WattsCuts.write(app, names: ["A/C"])
    #expect(await app.ai.ledger.store.entries().last?.failure == .deviceMissing)
    #expect(read.model == nil)
    #expect(read.ruleSource == nil)
  }
}

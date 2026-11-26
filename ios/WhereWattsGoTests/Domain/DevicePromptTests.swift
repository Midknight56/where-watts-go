import Foundation
import HybridKit
import HybridKitTesting
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

/// A device prompt that carries the raw answer schema makes a small on device model echo the schema back (Pixel probe
/// on Count My Hours, 25 Nov). The device gets one example and its answer; the cloud keeps the schema.
@MainActor
struct DevicePromptTests {
  static let bill = "From 2026-11-01\nTo 2026-11-30\nUse 320 kWh\nTotal $98.10"
  static let answer = #"{"period_start":{"value":"2026-11-01","quote":"From 2026-11-01"},"period_end":{"value":"2026-11-30","quote":"To 2026-11-30"},"kwh_billed":{"value":320,"quote":"Use 320 kWh"},"total_amount":{"value":98.1,"quote":"Total $98.10"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#

  @Test func theCutAndNoteExamplesPassTheSentenceChecks() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let words = try #require(app.wattsRules.writingWords)
    let cuts = try #require(app.deviceExample(.cuts))
    let answer = try JSONDecoder().decode(WattsCutsAnswer.self, from: Data(cuts.example.utf8))
    let tip = try #require(answer.cuts.first)
    #expect(answer.cuts.count == 1)
    #expect(checkCutTip(tip, names: ["Jade kiln"], words: words))
    let note = try #require(app.deviceExample(.note))
    let request = try JSONDecoder().decode(NoteText.self, from: Data(note.example.utf8))
    #expect(checkNoteRequest(request.body, kind: .readingsDiffer, words: words))
  }

  @Test func theDevicePromptHasOneExampleAndNoSchema() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(Self.answer, source: .onDevice)])
    _ = await app.readWattsBill(Self.bill)
    let fake = try #require(app.ai.backend as? FakeBackend)
    let sent = try #require(fake.requests.last)
    #expect(sent.route.startsOnDevice)
    for mark in ["\"properties\"", "\"$schema\"", "\"required\"", "\"additionalProperties\""] {
      #expect(!sent.prompt.contains(mark), "schema text \(mark) went to the device")
    }
    #expect(sent.prompt.components(separatedBy: "Example answer:").count == 2, "one example answer")
    #expect(sent.prompt.contains(Self.bill), "the bill text is still there")
  }
}

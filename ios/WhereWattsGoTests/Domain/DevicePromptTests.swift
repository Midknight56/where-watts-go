import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import WhereWattsGo

/// A device prompt that carries the raw answer schema makes a small on device model echo the schema back (Pixel probe
/// on Count My Hours, 25 Nov). The device gets one example and its answer; the cloud keeps the schema.
@MainActor
struct DevicePromptTests {
  static let bill = "From 2026-11-01\nTo 2026-11-30\nUse 320 kWh\nTotal $98.10"
  static let answer = #"{"period_start":{"value":"2026-11-01","quote":"From 2026-11-01"},"period_end":{"value":"2026-11-30","quote":"To 2026-11-30"},"kwh_billed":{"value":320,"quote":"Use 320 kWh"},"total_amount":{"value":98.1,"quote":"Total $98.10"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#

  @Test func theCutExampleUsesTheCheckedSentence() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let prompt = try #require(fixture.makeApp().wattsPrompt(.cuts, vars: ["thing_names": "[]"], onDevice: true))
    let example = try #require(prompt.components(separatedBy: "Example answer: ").dropFirst().first)
    #expect(example.contains("Start with the Jade kiln."))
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

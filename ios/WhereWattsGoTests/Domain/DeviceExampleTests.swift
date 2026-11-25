import Foundation
import HybridKit
import Testing
@testable import WhereWattsGo

@MainActor
struct DeviceExampleTests {
  @Test func everyDeviceExampleAnswerFitsItsSchema() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    for feature in WattsFeature.allCases where feature.mode != .onlyInCloud {
      let example = try #require(app.deviceExample(feature), "\(feature) has no device example")
      let guardFor = try #require(app.guards[feature.schema])
      let json = try JSONValue(data: Data(example.example.utf8))
      #expect(guardFor.validate(json).isEmpty, "\(feature) example answer does not fit \(feature.schema)")
    }
  }

  /// A field the example leaves null comes back from the phone's model as words ("1500"), and the shape refuses it
  /// (Pixel probe, 25 Nov). Every field in every example holds a filled value.
  @Test func noDeviceExampleLeavesAFieldNull() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    for feature in WattsFeature.allCases where feature.mode != .onlyInCloud {
      let example = try #require(app.deviceExample(feature))
      #expect(!example.example.contains("null"), "\(feature) example leaves a field null: \(example.example)")
    }
  }

  @Test func theLabelExampleIsTheOneProvenOnThePixel() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let label = try #require(fixture.makeApp().deviceExample(.label))
    #expect(label.input == "Label: Kestrel QX-73 137 W 119 V 1.15 A 263 kWh per year")
  }

  @Test func theCloudPromptKeepsTheSchema() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let cloud = try #require(app.wattsPrompt(.bill, vars: ["text": DevicePromptTests.bill]))
    #expect(cloud.contains("\"properties\""))
    let device = try #require(app.wattsPrompt(.bill, vars: ["text": DevicePromptTests.bill], onDevice: true))
    #expect(!device.contains("\"properties\""))
  }
}

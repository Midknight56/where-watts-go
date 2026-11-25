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

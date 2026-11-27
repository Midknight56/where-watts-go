import Foundation
import HybridKit
import Testing
@testable import WhereWattsGo

@MainActor
struct WattsAskTests {
  private func request(_ feature: String) -> AppModel.SendRequest {
    AppModel.SendRequest(feature: feature, title: "Label values", modelName: "light", text: "Label: 120 V 2 A")
  }

  @Test func oldTextApprovalStillAsksAndSendAddsNoStandingApproval() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    app.consent.textFeatures = ["f2_label"]
    let first = Task { await app.askBeforeCloud(request("f2_label")) }
    while WattsAsk.shared.request == nil { await Task.yield() }
    #expect(WattsAsk.shared.request?.feature == "f2_label")
    WattsAsk.shared.finish(true)
    #expect(await first.value)
    #expect(app.consent.textFeatures == ["f2_label"])
    #expect(WattsAsk.shared.request == nil)
  }

  @Test func notNowSendsNothingAndKeepsNoYes() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let before = app.payloads.count
    let ask = Task { await app.askBeforeCloud(request("f7_cuts")) }
    while WattsAsk.shared.request == nil { await Task.yield() }
    WattsAsk.shared.finish(false)
    #expect(await ask.value == false)
    #expect(app.consent.textFeatures.isEmpty)
    #expect(app.payloads.count == before)
  }

  @Test func aPhotoAsksOnTheSheetEveryTimeAndKeepsNoYes() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    for _ in 0..<2 {
      var photo = request("f5_meter")
      photo.files = [FilePart(mimeType: "image/jpeg", data: Data([0xff]))]
      let ask = Task { await app.askBeforeCloud(photo) }
      while WattsAsk.shared.request == nil { await Task.yield() }
      #expect(WattsAsk.shared.request?.feature == "f5_meter")
      WattsAsk.shared.finish(true)
      #expect(await ask.value)
    }
    #expect(app.consent.textFeatures.isEmpty)
  }

  @Test func everyWattsFeatureIsRegisteredForEvents() {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.ai.featureIds == Set(WattsFeature.allCases.map(\.rawValue)))
    #expect(app.ai.featureIds.contains("f7_cuts"))
  }
}

import Foundation
import HybridKit
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

/// What the synced records may hold: derived fields go up as null, and no field from shared/tables/device_only.json.
@MainActor
struct WattsSyncRulesTests {
  private func keys(_ value: JSONValue) -> [String] {
    switch value {
    case let .object(fields): fields.flatMap { [$0.key] + keys($0.value) }
    case let .array(items): items.flatMap(keys)
    default: []
    }
  }

  @Test func aSavedBillCarriesItsSplitAsNullAndNoDeviceOnlyField() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.startTestWorkspace(name: "Studio"))
    #expect(app.saveWattsThing(WattsThing(name: "Fan", watts: 60, hoursPerDay: 5), photo: Data([1, 2, 3])))
    let use = BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: 400, totalAmount: 15000)
    let details = WattsBillPrivate(billText: "Total 150.00", accountNumber: "DUMMY ACCOUNT", customerName: "SAMPLE CUSTOMER",
                                   serviceAddress: "SAMPLE ADDRESS")
    #expect(app.saveWattsBill(id: "bill-rules", bill: BillFields(use: use), details: details))

    let bill = try #require(app.store.records["bill/bill-rules"])
    #expect(bill["split"] == .null)
    #expect(app.wattsSplit(for: nil) != nil)

    let deviceOnly = try JSONDecoder().decode([String].self,
                                              from: Data(contentsOf: app.shared.appending(path: "tables/device_only.json")))
    #expect(deviceOnly.contains("photo_local_id"))
    for (path, record) in app.store.records {
      let hits = Set(keys(record)).intersection(deviceOnly)
      #expect(hits.isEmpty, "\(path) holds \(hits.sorted())")
    }
  }

  /// A rate card is saved under the id every platform gives it (shared/fixtures/logic/card_ids.json, first case).
  @Test func aRateCardIsSavedUnderItsSharedId() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.startTestWorkspace(name: "Studio"))
    var job = CloudJob(id: "job-rates", kind: "f6_rates", feature: "f6_rates",
                       payload: #"{"text":"The fixed charge is $9.","source":"City Power public schedule"}"#,
                       deviceId: app.prefs.deviceId, now: .now, approved: true)
    job.status = .done
    job.result = #"[{"topic":"fixed_charge","quote":"The fixed charge is $9."}]"#
    app.applyWattsRateJob(job)
    #expect(app.store.records["card/f8e4483b-4c63-311f-973e-97c35aecfd52"] != nil)
    #expect(app.wattsCards.map(\.id) == ["f8e4483b-4c63-311f-973e-97c35aecfd52"])
  }
}

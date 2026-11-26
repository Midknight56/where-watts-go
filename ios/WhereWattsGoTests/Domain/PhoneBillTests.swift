import Foundation
import HybridKit
import Testing
import WhereWattsGoLogic
@testable import WhereWattsGo

private struct PhoneBillCase: Decodable {
  struct Fields: Decodable, Equatable {
    let period_start: String
    let period_end: String
    let kwh_billed: Double
    let total_amount: Int
    let fixed_charges: Int?
    let reading_kind: ReadingKind
    let prev_reading: Double?
    let curr_reading: Double?

    init(_ bill: BillFields) {
      period_start = bill.use.periodStart
      period_end = bill.use.periodEnd
      kwh_billed = bill.use.kwhBilled
      total_amount = bill.use.totalAmount
      fixed_charges = bill.fixedCharges
      reading_kind = bill.readingKind
      prev_reading = bill.previousReading
      curr_reading = bill.currentReading
    }
  }

  let name: String
  let line: String
  let raw: String
  let expect: Fields
}

@MainActor
struct PhoneBillTests {
  @Test func thePhonesBillAnswersAreRead() async throws {
    struct Fixture: Decodable { let cases: [PhoneBillCase] }
    let url = Rig.sharedURL.appending(path: "fixtures/logic/phone_bills.json")
    let samples = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)).cases
    #expect(samples.count == 4)
    for sample in samples {
      let fixture = WorkspaceFixture()
      defer { fixture.cleanUp() }
      let app = fixture.makeApp(steps: [.answer(sample.raw, source: .onDevice)], online: false)
      let bill = await app.readWattsBill(sample.line)?.value.bill
      #expect(bill.map(PhoneBillCase.Fields.init) == sample.expect, Comment(rawValue: sample.name))
    }
  }
}

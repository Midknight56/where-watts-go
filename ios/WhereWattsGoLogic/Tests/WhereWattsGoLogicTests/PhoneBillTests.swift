import Foundation
import HybridKit
import Testing
import WhereWattsGoLogic

struct PhoneBillCase: FixtureCase {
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

let phoneBillFixtures = FixtureFile<PhoneBillCase>(path: "logic/phone_bills.json")

struct PhoneBillTests {
    @Test(arguments: try phoneBillFixtures.load())
    func thePhonesBillAnswersAreRead(_ sample: PhoneBillCase) throws {
        let root = try sharedURL().appending(path: "schemas")
        let parents = try SchemaGuard.folder(root)
        let billSchema = try JSONValue(data: Data(contentsOf: root.appending(path: "ai/f4_bill.schema.json")))
        let schema = SchemaGuard(schema: billSchema, resolve: { path in
            path.split(separator: "/").last.flatMap { parents[String($0)]?.schema }
        })
        let answer = WattsAnswerDecoder.decode(
            BillAnswer.self, text: sample.raw, feature: "f4_bill", onDevice: true, validate: schema.isValid(json:)
        )
        let bill = answer.flatMap { checkBill(text: sample.line, answer: $0).bill }
        #expect(bill.map(PhoneBillCase.Fields.init) == sample.expect, "\(sample.name)")
    }
}

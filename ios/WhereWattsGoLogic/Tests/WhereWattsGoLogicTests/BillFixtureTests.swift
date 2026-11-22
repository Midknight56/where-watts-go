import Testing
import WhereWattsGoLogic

struct BillCase: FixtureCase {
    let name: String
    let text: String
    let answer: BillAnswer
    let expect: BillCheck
}

let billFixtures = FixtureFile<BillCase>(path: "ai/f4_bills.json")

struct BillFixtureTests {
    @Test("bill: $name", arguments: try billFixtures.load())
    func bill(_ sample: BillCase) {
        #expect(checkBill(text: sample.text, answer: sample.answer) == sample.expect)
    }
}

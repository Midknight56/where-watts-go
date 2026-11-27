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
    @Test(arguments: [("71,22 $", 71.22, 7122), ("58,17", 58.17, 5817), ("40 000 $", 40000, 4000000)])
    func readsQuotedBillMoney(quote: String, amount: Double, cents: Int) {
        let checked = checkBill(text: "Amount due " + quote, answer: BillAnswer(totalAmount: Quoted(value: amount, quote: quote)))
        #expect(checked.partial?.totalAmount == cents)
    }

    @Test func spaceThousandsNeedALabelAndAllTheirDigits() {
        let quote = "TOTAL kWh: 1 015"
        #expect(quotesNumber(quote, fact: Quoted(value: 1015, quote: quote)))
        #expect(!quotesNumber(quote, fact: Quoted(value: 15, quote: "015")))
        #expect(!quotesNumber("1 015 kWh", fact: Quoted(value: 1015, quote: "1 015 kWh")))
    }

    @Test("bill: $name", arguments: try billFixtures.load())
    func bill(_ sample: BillCase) {
        #expect(checkBill(text: sample.text, answer: sample.answer) == sample.expect)
    }
}

import Testing
import WhereWattsGoLogic

@Suite("split lines over and under the bill (S08)")
struct SplitLineTests {
    private let ac = ThingUse(name: "A/C", watts: 1350, hoursPerDay: 8, dutyPercent: 50)

    private func bill(_ kwh: Double) -> BillUse {
        BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: kwh, totalAmount: 15000)
    }

    @Test("says what the list adds up to when it is over the bill")
    func overBill() throws {
        let split = try splitBill([ac], bill: bill(100))
        let slice = try #require(split.slices.first)
        let strings = try DomainData(shared: sharedURL()).strings
        #expect(split.state == .over)
        #expect(split.explainedKwh == 162)
        #expect(split.billedKwh == 100)
        #expect(splitLine(split, strings: strings) == "Your list adds up to 162 kWh. The bill shows 100 kWh.")
        #expect(sliceLine(split, slice, currency: "USD", strings: strings) == "162 kWh · about $243")
    }

    @Test("keeps the under case wording")
    func underBill() throws {
        let split = try splitBill([ac], bill: bill(400))
        let slice = try #require(split.slices.first)
        let strings = try DomainData(shared: sharedURL()).strings
        #expect(splitLine(split, strings: strings) == "Your list explains 162 of 400 kWh.")
        #expect(sliceLine(split, slice, currency: "USD", strings: strings) == "162 kWh · $61 of your $150")
    }

    @Test("has no split line and a plain energy row without a bill")
    func noBill() throws {
        let split = try splitBill([ac], bill: nil)
        let slice = try #require(split.slices.first)
        let strings = try DomainData(shared: sharedURL()).strings
        #expect(splitLine(split, strings: strings) == nil)
        #expect(sliceLine(split, slice, currency: "USD", strings: strings) == "5.4 kWh")
    }

    @Test("has no split line when the list matches the bill")
    func exactBill() throws {
        let split = try splitBill([ac], bill: bill(162))
        let slice = try #require(split.slices.first)
        let strings = try DomainData(shared: sharedURL()).strings
        #expect(split.state == .exact)
        #expect(splitLine(split, strings: strings) == nil)
        #expect(sliceLine(split, slice, currency: "USD", strings: strings) == "162 kWh · $150 of your $150")
    }
}

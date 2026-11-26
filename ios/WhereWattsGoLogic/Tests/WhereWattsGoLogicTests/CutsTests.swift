import Testing
import WhereWattsGoLogic

struct CutCase: FixtureCase {
    struct Answer: Decodable {
        let cuts: [CutText]
    }

    let name: String
    let names: [String]
    let saving: Savings
    let answer: Answer
    let expect: FilledCut
}

let cutFixtures = FixtureFile<CutCase>(path: "ai/f7_cuts.json")

struct CutsTests {
    @Test("cut: $name", arguments: try cutFixtures.load())
    func cuts(_ sample: CutCase) {
        let filled = sample.answer.cuts.map {
            fillCut($0, names: sample.names, saving: sample.saving, currency: "USD")
        }
        #expect(filled == [sample.expect])
    }
}

@Suite("cut line with the hours now (S09)")
struct CutLineTests {
    @Test("fills HOURS_NOW from the thing, 8 h to 7 h")
    func fillsHoursNow() throws {
        let inputs = try SavingsInputs.load()
        let days = try #require(periodDays(inputs.bill.periodStart, inputs.bill.periodEnd))
        let saving = try #require(savings(inputs.thing, change: .oneHourLess, days: Double(days), rate: allInRate(inputs.bill)))
        #expect(saving.hoursNow == 8)
        let strings = try DomainData(shared: sharedURL()).strings
        let cut = builtinCut(thingName: "A/C", strings: strings)
        #expect(fillCut(cut, names: ["A/C"], saving: saving, currency: "USD") == FilledCut(
            ok: true, text: "Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month."
        ))
    }

    @Test("keeps thing names in saving order")
    func keepsSavingOrder() {
        let names = ["Lamp", "Fan"]
        #expect(cloudCutsBody(thingNames: names).thingNames == names)
    }
}

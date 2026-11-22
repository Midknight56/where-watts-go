import Testing
import WhereWattsGoLogic

struct MeterCase: FixtureCase {
    struct Answer: Decodable {
        let digits: String
    }

    let name: String
    let at: String
    let last: Reading?
    let answer: Answer
    let expect: MeterCheck
}

let meterFixtures = FixtureFile<MeterCase>(path: "ai/f5_meter.json")

struct MeterTests {
    @Test("meter: $name", arguments: try meterFixtures.load())
    func meter(_ sample: MeterCase) {
        #expect(checkMeter(digits: sample.answer.digits, at: sample.at, last: sample.last) == sample.expect)
    }
}

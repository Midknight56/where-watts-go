import Testing
import WhereWattsGoLogic

struct HoursCase: FixtureCase {
    struct Answer: Decodable {
        let items: [HoursItem]
    }

    let name: String
    let names: [String]
    let answer: Answer
    let expect: HoursMatch
    let expect_case_insensitive: HoursMatch?
}

let hoursFixtures = FixtureFile<HoursCase>(path: "ai/f3_lines.json")

struct HoursFixtureTests {
    @Test("hours: $name", arguments: try hoursFixtures.load())
    func hours(_ sample: HoursCase) {
        #expect(matchHours(sample.answer.items, names: sample.names) == (sample.expect_case_insensitive ?? sample.expect))
    }
}

import Testing
import WhereWattsGoLogic

struct RateCase: FixtureCase {
    struct Answer: Decodable {
        let cards: [RateCard]
    }

    let name: String
    let schedule: String
    let answer: Answer
    let expect: [RateCard]
}

let rateFixtures = FixtureFile<RateCase>(path: "ai/f6_rates.json")

struct RateTests {
    @Test("rates: $name", arguments: try rateFixtures.load())
    func rates(_ sample: RateCase) throws {
        let data = try DomainData(shared: sharedURL())
        #expect(checkRateCards(schedule: sample.schedule, cards: sample.answer.cards, topics: data.rateTopics) == sample.expect)
    }
}

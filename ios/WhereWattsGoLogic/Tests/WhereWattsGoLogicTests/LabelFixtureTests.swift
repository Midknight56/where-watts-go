import Testing
import WhereWattsGoLogic

struct LabelCase: FixtureCase {
    let name: String
    let text: String
    let answer: LabelAnswer
    let expect: LabelCheck
}

let labelFixtures = FixtureFile<LabelCase>(path: "ai/f2_labels.json")

struct LabelFixtureTests {
    @Test("label: $name", arguments: try labelFixtures.load())
    func label(_ sample: LabelCase) throws {
        let data = try DomainData(shared: sharedURL())
        #expect(checkLabel(text: sample.text, answer: sample.answer, limits: data.wattLimits) == sample.expect)
    }

    @Test func aQuoteCanStateWattsInKilowatts() throws {
        let data = try DomainData(shared: sharedURL())
        let fact = Quoted(value: 1200.0, quote: "1,2 kW")
        let checked = checkLabel(text: "Power: 1,2 kW  230V", answer: LabelAnswer(watts: fact), limits: data.wattLimits)
        #expect(checked.facts.watts == fact)
        #expect(checked.refused.isEmpty)
    }

    @Test(arguments: [
        ("Rated 230V", "Rated 230 V", true),
        ("Rated 230 V", "Rated 230V", true),
        ("Rated 230V", "Rated 230 volts", false),
        ("Rated 230Volts", "Rated 230 V", false),
        ("Rated 230V", "Rated 230 v", false),
        ("Rated 230V", "Rated 230  V", false),
        ("Rated 230V", "Rated 230\tV", false),
        ("Rated  230V", "Rated 230 V", false),
    ])
    func labelQuoteAllowsOnlyOneSpaceBetweenNumberAndUnit(text: String, quote: String, accepted: Bool) throws {
        let limits = try DomainData(shared: sharedURL()).wattLimits
        let fact = Quoted(value: 230.0, quote: quote)
        let checked = checkLabel(text: text, answer: LabelAnswer(volts: fact), limits: limits)
        #expect(checked.facts.volts == (accepted ? fact : nil))
    }

    @Test func aValueMissingFromTheLabelStaysBlank() throws {
        let data = try DomainData(shared: sharedURL())
        let result = checkLabel(
            text: "Rated 120 V",
            answer: LabelAnswer(watts: Quoted(value: 60, quote: "Rated 120 V")),
            limits: data.wattLimits
        )
        #expect(result.facts.watts == nil)
        #expect(result.refused == ["watts"])
    }
}

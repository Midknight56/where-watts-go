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
        #expect(checked.facts.volts == (accepted ? Quoted(value: 230, quote: text) : nil))
    }

    @Test(arguments: [("60W", "60 W"), ("60 W", "60W"), ("+60.5hZ", "+60.5 hZ"), ("+60.5Ma", "+60.5 Ma")])
    func labelKeepsTheOriginalUnitSpacing(text: String, quote: String) throws {
        let limits = try DomainData(shared: sharedURL()).wattLimits
        let amount = text.hasPrefix("+") ? 60.5 : 60
        let answer = LabelAnswer(watts: Quoted(value: amount, quote: quote))
        let checked = checkLabel(text: "Rated " + text, answer: answer, limits: limits)
        #expect(checked.facts.watts == Quoted(value: amount, quote: text))
        #expect(checked.refused.isEmpty)
    }

    @Test func labelWillNotChangeTwoSpacesOrBorrowRangeDigits() throws {
        let limits = try DomainData(shared: sharedURL()).wattLimits
        for (text, quote) in [("60W 230V", "60 W 230 V"), ("60W", "60\u{00A0}W"), ("60Wé", "60 W")] {
            let checked = checkLabel(text: text, answer: LabelAnswer(watts: Quoted(value: 60, quote: quote)), limits: limits)
            #expect(checked.refused == ["watts"])
        }
        let text = "Model 2200W 220-240V"
        for (amount, quote) in [(220.0, "2200W"), (240.0, "240 V")] {
            let checked = checkLabel(text: text, answer: LabelAnswer(volts: Quoted(value: amount, quote: quote)), limits: limits)
            #expect(checked.refused == ["volts"])
        }
        #expect(!quotesNumber("Total 60kWh", fact: Quoted(value: 60, quote: "60 kWh")))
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

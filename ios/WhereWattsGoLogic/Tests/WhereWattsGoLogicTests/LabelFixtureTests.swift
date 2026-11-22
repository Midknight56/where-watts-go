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

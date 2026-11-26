import Foundation
import HybridKit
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

    @Test(arguments: [
        ("Power: 1,2 kW  230V", "1,2 kW", "1,2 kW", 1200.0),
        ("Power: 1,200 W  230V", "1,200 W", "1,200 W", 1200.0),
        ("Power: 1,2 W  230V", "1,2", "1,2 W", 1.2),
    ])
    func deviceLabelReadsTextValues(_ line: String, _ power: String, _ quote: String, _ watts: Double) throws {
        let root = try sharedURL()
        let limits = try DomainData(shared: root).wattLimits
        let schemas = root.appending(path: "schemas")
        let parents = try SchemaGuard.folder(schemas)
        let labelSchema = try JSONValue(data: Data(contentsOf: schemas.appending(path: "ai/f2_label.schema.json")))
        let schema = SchemaGuard(schema: labelSchema, resolve: { path in
            path.split(separator: "/").last.flatMap { parents[String($0)]?.schema }
        })
        let raw = #"""
        {"watts":{"value":"\#(power)","quote":"\#(quote)"},"volts":{"value":"230V","quote":"230V"},"amps":null,"kwh_per_year":null}
        """#
        let answer = WattsAnswerDecoder.decode(
            LabelAnswer.self, text: raw, feature: "f2_label", onDevice: true, validate: schema.isValid(json:)
        )
        let checked = answer.map { checkLabel(text: line, answer: $0, limits: limits) }
        #expect(checked?.facts.watts == Quoted(value: watts, quote: quote))
        #expect(checked?.facts.volts == Quoted(value: 230, quote: "230V"))
        #expect(checked?.refused == [])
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

import Foundation
import HybridKit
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

private struct PhoneMeterRecount: Decodable {
    struct Sample: Decodable, Sendable, CustomTestStringConvertible {
        let id: String
        let raw: String
        let expected: Expected
        var testDescription: String { id }
    }

    enum Expected: Decodable, Sendable {
        case reading(Double), reason(String), invalid

        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            if value.decodeNil() { self = .invalid }
            else if let reading = try? value.decode(Double.self) { self = .reading(reading) }
            else { self = .reason(try value.decode(String.self)) }
        }
    }

    let cases: [Sample]
    let edges: [Sample]

    static func load() throws -> [Sample] {
        let url = try sharedURL().appending(path: "fixtures/meter-phone-recount.json")
        let fixture = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        struct Serial: Decodable { let before, after, withDuplicateSerial, withSeparateSerial: String }
        let serialURL = url.deletingLastPathComponent().appending(path: "meter-serial-sweep.json")
        let serial = try JSONDecoder().decode(Serial.self, from: Data(contentsOf: serialURL))
        return fixture.cases + fixture.edges + [
            Sample(id: "serial sweep: original output", raw: serial.before, expected: .reason("unit")),
            Sample(id: "serial sweep: no serial field", raw: serial.after, expected: .reading(884213)),
            Sample(id: "serial sweep: duplicate serial", raw: serial.withDuplicateSerial, expected: .reason("digits")),
            Sample(id: "serial sweep: separate serial", raw: serial.withSeparateSerial, expected: .reading(912)),
        ]
    }
}

struct PhoneMeterTests {
    @Test(arguments: try PhoneMeterRecount.load())
    fileprivate func recordedPhoneMeterAnswers(_ sample: PhoneMeterRecount.Sample) throws {
        let root = try sharedURL()
        let url = root.appending(path: "schemas/ai/f5_meter_device.schema.json")
        let schema = SchemaGuard(schema: try JSONValue(data: Data(contentsOf: url)))
        let rules = try JSONDecoder().decode(MeterPhotoRules.self, from: Data(contentsOf: root.appending(path: "rules/meter-photo.json")))
        let answer = WattsAnswerDecoder.decode(
            MeterPhotoAnswer.self, text: sample.raw, feature: "f5_meter_device",
            onDevice: true, validate: schema.isValid(json:)
        )
        let actual = answer.map { checkMeter($0, at: "2026-10-31", last: nil, rules: rules, onDevice: true) }
        switch sample.expected {
        case let .reading(value): #expect(actual?.reading?.value == value)
        case let .reason(reason): #expect(actual?.reason?.rawValue == reason)
        case .invalid: #expect(actual == nil)
        }
    }
}

import Foundation
import Testing
import WhereWattsGoLogic

struct DeviceHoursCase: FixtureCase {
    let name: String
    let line: String
    let items: [HoursItem]
    let guessed: [String]
}

struct DeviceBillCase: FixtureCase {
    let name: String
    let start: Quoted<String>
    let end: Quoted<String>
    let fixed: Quoted<Double>?
    let refused: [String]
}

private struct DeviceReadFixtures: Decodable {
    let hours: [DeviceHoursCase]
    let bills: [DeviceBillCase]
}

private func deviceReadFixtures() throws -> DeviceReadFixtures {
    let path = try sharedURL().appending(path: "fixtures/logic/device_reads.json")
    return try JSONDecoder().decode(DeviceReadFixtures.self, from: Data(contentsOf: path))
}

private func deviceReadRules() throws -> DeviceReadRules {
    let path = try sharedURL().appending(path: "rules/device-reads.json")
    return try JSONDecoder().decode(DeviceReadRules.self, from: Data(contentsOf: path))
}

struct DeviceReadTests {
    @Test(arguments: try deviceReadFixtures().hours)
    func deviceHoursNeedEvidence(_ sample: DeviceHoursCase) throws {
        let names = sample.items.map(\.thingName)
        let got = deviceHoursGuesses(line: sample.line, names: names, items: sample.items, rules: try deviceReadRules())
        #expect(got.map(\.thingName) == sample.guessed)
    }

    @Test(arguments: try deviceReadFixtures().bills)
    func billFieldsNeedEvidenceOnDevice(_ sample: DeviceBillCase) throws {
        let text = [sample.start.quote, sample.end.quote, sample.fixed?.quote].compactMap { $0 }.joined(separator: "\n")
        let answer = BillAnswer(periodStart: sample.start, periodEnd: sample.end, fixedCharges: sample.fixed)
        #expect(checkBill(text: text, answer: answer).refused.isEmpty)
        let checked = checkBill(text: text, answer: answer, deviceRules: try deviceReadRules())
        #expect(checked.refused == sample.refused)
    }
}

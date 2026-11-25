import Foundation
import Testing
import WhereWattsGoLogic

/// shared/fixtures/logic/hours_all_day.json, the same cases web and Android replay.
struct AllDayCase: FixtureCase {
    let name: String
    let line: String
    let names: [String]
    let items: [HoursItem]
    let expect: [HoursItem]
}

struct UnreadCase: FixtureCase {
    let name: String
    let line: String
    let names: [String]
    let items: [HoursItem]
    let unread: [String]
}

let allDayFixtures = FixtureFile<AllDayCase>(path: "logic/hours_all_day.json")

struct NightCase: FixtureCase {
    let name: String
    let line: String
    let names: [String]
    let items: [HoursItem]
    let kept: [HoursItem]
    let guessed: [String]
}

private struct UnreadContents: Decodable { let unread: [UnreadCase] }
private struct NightContents: Decodable { let night: [NightCase] }

func nightCases() throws -> [NightCase] {
    try JSONDecoder().decode(NightContents.self, from: allDayFixtures.data()).night
}

func unreadCases() throws -> [UnreadCase] {
    try JSONDecoder().decode(UnreadContents.self, from: allDayFixtures.data()).unread
}

struct HoursAllDayTests {
    @Test("all day: $name", arguments: try allDayFixtures.load())
    func allDay(_ sample: AllDayCase) {
        #expect(allDayHours(line: sample.line, names: sample.names, items: sample.items) == sample.expect)
    }

    @Test("unread: $name", arguments: try unreadCases())
    func unread(_ sample: UnreadCase) {
        #expect(unreadThings(line: sample.line, names: sample.names, items: sample.items) == sample.unread)
    }

    /// "All night" names no number: the model's hours for that thing are refused, as web and Android do.
    @Test("night: $name", arguments: try nightCases())
    func night(_ sample: NightCase) {
        let said = allDayHours(line: sample.line, names: sample.names, items: sample.items)
        let refused = nightGuesses(line: sample.line, names: sample.names, items: said)
        #expect(refused.map(\.thingName) == sample.guessed)
        #expect(said.filter { !refused.contains($0) } == sample.kept)
    }

    @Test func everyNightCaseIsReplayed() throws {
        #expect(try nightCases().count == 12)
    }
}

import Foundation
import Testing
import WhereWattsGoLogic

struct NoISODatesTests {
    private func check(_ text: String, _ name: String) {
        #expect(text.range(of: #"[0-9]{4}-[0-9]{2}-[0-9]{2}"#, options: .regularExpression) == nil, "\(name)")
    }

    @Test func sharedStringsHaveNoISODate() throws {
        let data = try Data(contentsOf: sharedURL().appending(path: "tables/strings.domain.en.json"))
        for (key, value) in try JSONDecoder().decode([String: String].self, from: data) {
            check(value, key)
        }
    }

    @Test func promptsHaveNoISODate() throws {
        let prompts = try sharedURL().appending(path: "prompts")
        for url in try FileManager.default.contentsOfDirectory(at: prompts, includingPropertiesForKeys: nil)
            where url.pathExtension == "txt" {
            check(try String(contentsOf: url, encoding: .utf8), url.lastPathComponent)
        }
    }

    @Test(arguments: try noteFixtures.load())
    func noteFixtureHasNoISODate(_ sample: NoteCaseFixture) {
        for value in sample.values.values { check(value, sample.name) }
        check(sample.expect.subject ?? "", sample.name)
        check(sample.expect.body ?? "", sample.name)
        let filled = fillNote(sample.answer, values: sample.values)
        check(filled.subject ?? "", sample.name)
        check(filled.body ?? "", sample.name)
    }

    @Test("the built in note shows formatted dates", arguments: [NoteCase.estimated, .readingsDiffer])
    func builtInNote(_ kind: NoteCase) throws {
        let strings = try DomainData(shared: sharedURL()).strings
        let rows = [Reading(at: "2026-10-01", value: 500), Reading(at: "2026-10-31", value: 900)]
        let note = fillNote(builtinNote(kind, strings: strings), values: [
            "NAME": "SAMPLE CUSTOMER", "ACCOUNT": "DUMMY ACCOUNT",
            "BILL_DATE": try formatBillDate(periodEnd: "2026-10-31"),
            "READINGS_TABLE": try formatReadingsTable(rows, strings: strings),
        ])
        #expect(note.ok)
        let body = try #require(note.body)
        check((note.subject ?? "") + body, "built-in note")
        #expect(body.contains("dated Oct 31, 2026"))
        #expect(body.contains("Oct 1 · 500\nOct 31 · 900"))
    }
}

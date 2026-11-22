import Testing
import WhereWattsGoLogic

struct NoteCaseFixture: FixtureCase {
    let name: String
    let values: [String: String]
    let answer: NoteText
    let expect: FilledNote
}

let noteFixtures = FixtureFile<NoteCaseFixture>(path: "ai/f8_note.json")

struct SlotsTests {
    @Test("note: $name", arguments: try noteFixtures.load())
    func notes(_ sample: NoteCaseFixture) {
        #expect(fillNote(sample.answer, values: sample.values) == sample.expect)
    }
}

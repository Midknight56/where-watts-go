import Testing
import WhereWattsGoLogic

struct CardIdCase: FixtureCase {
    let source: String
    let topic: String
    let quote: String
    let id: String

    var name: String { id }
}

let cardIdFixtures = FixtureFile<CardIdCase>(path: "logic/card_ids.json")

struct CardIdTests {
    @Test("card id: $name", arguments: try cardIdFixtures.load())
    func cardIds(_ sample: CardIdCase) {
        #expect(cardId(source: sample.source, topic: sample.topic, quote: sample.quote) == sample.id)
    }
}

public struct RateCard: Codable, Equatable, Sendable {
    public let topic: String
    public let quote: String

    public init(topic: String, quote: String) {
        self.topic = topic
        self.quote = quote
    }
}

public func checkRateCards(schedule: String, cards: [RateCard], topics: Set<String>) -> [RateCard] {
    cards.filter { topics.contains($0.topic) && exactQuote(schedule, quote: $0.quote) }
}

public func cloudRateBody(schedule: String) -> [String: String] {
    ["schedule": schedule]
}

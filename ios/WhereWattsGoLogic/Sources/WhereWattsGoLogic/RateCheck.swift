import Foundation
import CryptoKit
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

/// A rate card's id, the same on every platform: the name based (version 3, MD5) UUID of the UTF-8 bytes
/// source + LF + topic + LF + quote, lowercased, as Android's UUID.nameUUIDFromBytes gives.
public func cardId(source: String, topic: String, quote: String) -> String {
    var bytes = Array(Insecure.MD5.hash(data: Data("\(source)\n\(topic)\n\(quote)".utf8)))
    bytes[6] = (bytes[6] & 0x0f) | 0x30
    bytes[8] = (bytes[8] & 0x3f) | 0x80
    let hex = bytes.map { String(format: "%02x", $0) }.joined()
    let cuts = [8, 12, 16, 20].map { hex.index(hex.startIndex, offsetBy: $0) }
    return [hex[..<cuts[0]], hex[cuts[0]..<cuts[1]], hex[cuts[1]..<cuts[2]], hex[cuts[2]..<cuts[3]], hex[cuts[3]...]]
        .joined(separator: "-")
}

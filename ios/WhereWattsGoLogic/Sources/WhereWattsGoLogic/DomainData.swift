import Foundation

public struct DomainStrings: Decodable, Sendable {
    public let period: String
    public let meterCompare: String
    public let wattsValue: String
    public let typicalFrom: String
    public let typicalRowSource: String
    public let typicalSource: String
    public let typicalHours: String
    public let typicalHoursDay: String
    public let billShare: String
    public let billShareOver: String
    public let energyKwh: String
    public let splitExplains: String
    public let splitOver: String
    public let thingBillShare: String
    public let estimateNotice: String
    public let cutBuiltin: String
    public let noteSubject: String
    public let noteBodyRequest: String
    public let noteBodyEstimated: String
    public let noteBodyReadingsDiffer: String
}

public struct WattLimits: Decodable, Sendable {
    public let minimum: Double
    public let maximum: Double

    public init(minimum: Double, maximum: Double) {
        self.minimum = minimum
        self.maximum = maximum
    }
}

public struct DomainData: Sendable {
    public let strings: DomainStrings
    public let wattLimits: WattLimits
    public let rateTopics: Set<String>

    public init(shared: URL) throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        strings = try decoder.decode(
            DomainStrings.self, from: Data(contentsOf: shared.appending(path: "tables/strings.domain.en.json"))
        )
        let domain = try decoder.decode(
            DomainEnums.self, from: Data(contentsOf: shared.appending(path: "schemas/domain_enums.json"))
        )
        wattLimits = domain.definitions.watts
        rateTopics = Set(domain.definitions.cardTopic.values)
    }

    private struct DomainEnums: Decodable {
        struct Definitions: Decodable {
            struct CardTopic: Decodable {
                let values: [String]

                enum CodingKeys: String, CodingKey { case values = "enum" }
            }

            let watts: WattLimits
            let cardTopic: CardTopic
        }

        let definitions: Definitions

        enum CodingKeys: String, CodingKey { case definitions = "$defs" }
    }
}

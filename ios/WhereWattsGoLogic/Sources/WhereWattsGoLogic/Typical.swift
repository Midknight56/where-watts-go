import Foundation

public struct TypicalRow: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let watts: Double
    public let hoursPerMonthMin: Double?
    public let hoursPerMonthMax: Double?
    public let hoursPerDay: Double?
    public let dutyPercent: Double?
    public let source: String
    public let quote: String
}

public struct TypicalSource: Decodable, Sendable {
    public let name: String
    public let shortName: String
    public let url: String
    public let httpStatus: Int
    public let readDate: String
}

public struct TypicalPick: Equatable, Sendable {
    public enum Source: String, Sendable { case typical }

    public struct MonthlyHours: Equatable, Sendable {
        public let min: Double
        public let max: Double
    }

    public let name: String
    public let watts: Double
    public let volts: Double? = nil
    public let amps: Double? = nil
    public let kwhPerYear: Double? = nil
    public let quotes: [String: String]
    public let source: Source = .typical
    public let hoursPerDay: Double?
    public let hoursPerMonth: MonthlyHours?
}

public struct TypicalCard: Equatable, Sendable {
    public let name: String
    public let watts: String
    public let hours: String?
    public let source: String?
}

public struct Typical: Sendable {
    private struct File: Decodable {
        let rows: [TypicalRow]
        let sources: [String: TypicalSource]?
        let mainSource: String?
    }

    private let file: File

    public init(contentsOf url: URL) throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        file = try decoder.decode(File.self, from: Data(contentsOf: url))
    }

    public func typicalRows() -> [TypicalRow] {
        let english = Locale(identifier: "en")
        return file.rows.sorted { $0.name.compare($1.name, locale: english) == .orderedAscending }
    }

    public func source(for row: TypicalRow) -> TypicalSource? {
        file.sources?[row.source]
    }

    public func typicalHeader(strings: DomainStrings) -> String? {
        guard let main = file.mainSource, let source = file.sources?[main] else { return nil }
        return strings.typicalFrom.replacingFirst("{source}", with: source.shortName)
    }

    public func typicalCard(_ id: String, strings: DomainStrings) -> TypicalCard? {
        guard let row = file.rows.first(where: { $0.id == id }) else { return nil }
        let hours: String?
        if let daily = row.hoursPerDay {
            hours = strings.typicalHoursDay.replacingFirst("{hours}", with: displayNumber(daily))
        } else if let min = row.hoursPerMonthMin, let max = row.hoursPerMonthMax {
            hours = strings.typicalHours
                .replacingFirst("{min}", with: displayNumber(min))
                .replacingFirst("{max}", with: displayNumber(max))
        } else {
            hours = nil
        }

        let source = row.source == file.mainSource ? nil : source(for: row).map {
            strings.typicalRowSource.replacingFirst("{source}", with: $0.shortName)
        }
        return TypicalCard(name: row.name, watts: strings.wattsValue.replacingFirst("{value}", with: displayNumber(row.watts)),
                           hours: hours, source: source)
    }

    public func pickTypical(_ id: String) -> TypicalPick? {
        guard let row = file.rows.first(where: { $0.id == id }) else { return nil }
        let monthly: TypicalPick.MonthlyHours?
        if let min = row.hoursPerMonthMin, let max = row.hoursPerMonthMax {
            monthly = TypicalPick.MonthlyHours(min: min, max: max)
        } else {
            monthly = nil
        }
        return TypicalPick(name: row.name, watts: row.watts, quotes: ["watts": row.quote],
                           hoursPerDay: row.hoursPerDay, hoursPerMonth: monthly)
    }
}

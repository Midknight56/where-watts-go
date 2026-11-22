public struct HoursItem: Codable, Equatable, Sendable {
    public let thingName: String
    public let hoursPerDay: Double

    public init(thingName: String, hoursPerDay: Double) {
        self.thingName = thingName
        self.hoursPerDay = hoursPerDay
    }

    enum CodingKeys: String, CodingKey {
        case thingName = "thing_name"
        case hoursPerDay = "hours_per_day"
    }
}

public struct HoursMatch: Decodable, Equatable, Sendable {
    public let matched: [HoursItem]
    public let pick: [HoursItem]
    public let refused: [HoursItem]
}

public func matchHours(_ items: [HoursItem], names: [String]) -> HoursMatch {
    let known = Set(names.map { Array($0.utf8) })
    var matched: [HoursItem] = []
    var pick: [HoursItem] = []
    var refused: [HoursItem] = []
    for item in items {
        if !item.hoursPerDay.isFinite || !(0...24).contains(item.hoursPerDay) {
            refused.append(item)
        } else if known.contains(Array(item.thingName.utf8)) {
            matched.append(item)
        } else {
            pick.append(item)
        }
    }
    return HoursMatch(matched: matched, pick: pick, refused: refused)
}

public struct CloudHoursBody: Encodable, Sendable {
    public let line: String
    public let thingNames: [String]

    enum CodingKeys: String, CodingKey {
        case line
        case thingNames = "thing_names"
    }
}

public func cloudHoursBody(line: String, thingNames: [String]) -> CloudHoursBody {
    CloudHoursBody(line: line, thingNames: thingNames)
}

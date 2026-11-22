public struct MeterCheck: Decodable, Equatable, Sendable {
    public enum Reason: String, Decodable, Sendable {
        case digits, value, date, lower
    }

    public let ok: Bool
    public let reason: Reason?
    public let kwh: Double?
    public let perDay: Double?
    public let flag: String?
    public let reading: Reading?

    public init(
        ok: Bool, reason: Reason? = nil, kwh: Double? = nil, perDay: Double? = nil,
        flag: String? = nil, reading: Reading? = nil
    ) {
        self.ok = ok
        self.reason = reason
        self.kwh = kwh
        self.perDay = perDay
        self.flag = flag
        self.reading = reading
    }

    enum CodingKeys: String, CodingKey {
        case ok, reason, kwh, flag, reading
        case perDay = "per_day"
    }
}

public func checkMeter(digits: String, at: String, last: Reading?) -> MeterCheck {
    guard !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) }) else {
        return MeterCheck(ok: false, reason: .digits)
    }
    guard let value = Double(digits), value <= Double(maximumSafeInteger) else {
        return MeterCheck(ok: false, reason: .value)
    }

    let reading = Reading(at: at, value: value)
    let check = meterUse(reading, last: last)
    guard check.ok else { return check }
    return MeterCheck(ok: true, kwh: check.kwh, perDay: check.perDay, flag: check.flag, reading: reading)
}

public func cloudMeterBody(image: String, consent: Bool) -> [String: String]? {
    cloudLabelPhotoBody(image: image, consent: consent)
}

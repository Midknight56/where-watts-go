import Foundation

public struct MeterCheck: Decodable, Equatable, Sendable {
    public enum Reason: String, Decodable, Sendable {
        case unit, digits, value, date, lower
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

public struct MeterPhotoRules: Decodable, Sendable {
    public let units: Set<String>
    public let maxDeviceDigits: Int

    enum CodingKeys: String, CodingKey {
        case units
        case maxDeviceDigits = "max_device_digits"
    }
}

public struct MeterPhotoAnswer: Decodable, Sendable {
    public let digits: String
    public let unit: String?
    public let meterNumber: String?

    enum CodingKeys: String, CodingKey {
        case digits, unit
        case meterNumber = "meter_number"
    }

    public var wholeDigits: String { String(digits.prefix { $0 != "." }) }
}

public func checkMeter(
    _ answer: MeterPhotoAnswer, at: String, last: Reading?, rules: MeterPhotoRules, onDevice: Bool
) -> MeterCheck {
    if onDevice || answer.unit != nil {
        guard let unit = answer.unit, rules.units.contains(trimmed(unit).lowercased()) else {
            return MeterCheck(ok: false, reason: .unit)
        }
    }
    guard onDevice else { return checkMeter(digits: answer.digits, at: at, last: last) }

    let parts = answer.digits.utf8.split(separator: 46, omittingEmptySubsequences: false)
    guard (1...2).contains(parts.count), let whole = parts.first, whole.count <= rules.maxDeviceDigits,
          parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(isMeterDigit) }) else {
        return MeterCheck(ok: false, reason: .digits)
    }
    let reading = whole.drop(while: { $0 == 48 })
    if let serial = answer.meterNumber,
       serial.utf8.split(whereSeparator: { !isMeterDigit($0) }).contains(where: { group in
           group.drop(while: { $0 == 48 }).elementsEqual(reading)
       }) {
        return MeterCheck(ok: false, reason: .digits)
    }
    return checkMeter(digits: answer.wholeDigits, at: at, last: last)
}

private func isMeterDigit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }

public func checkMeter(digits: String, at: String, last: Reading?) -> MeterCheck {
    guard !digits.isEmpty, digits.utf8.allSatisfy(isMeterDigit) else {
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
